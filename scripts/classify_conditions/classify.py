"""
classify.py: find new condition terms and classify them with Claude.

In plain English, this script does five things, in order:
  1. Asks Databricks for every distinct condition code + description that the
     SQL rule in s_conditions does NOT already handle (no acute/chronic/disorder).
  2. Reads the seed CSV to see which codes have already been classified.
  3. Keeps only the NEW codes (the ones missing from the seed).
  4. Sends each new term to Claude with the frozen v1 prompt and reads back a category.
  5. Adds the new rows to the seed CSV and prints a summary.

Run it from the project root:
    python scripts/classify_conditions/classify.py --dry-run   (look, don't spend)
    python scripts/classify_conditions/classify.py             (classify for real)

After a real run: review rows with needs_review = Y, commit the seed,
then run `dbt seed` and `dbt build`.
"""

import argparse
import json
import os
import time
from pathlib import Path

import anthropic
import pandas as pd
from databricks import sql
from dotenv import load_dotenv

# Read the secrets (API key, Databricks host/path/token) from the .env file.
load_dotenv()


# ---------------------------------------------------------------------------
# Settings: everything you might want to change lives here, in one place.
# ---------------------------------------------------------------------------

MODEL = "claude-haiku-5-5"
PROMPT_VERSION = "v1"        # must match a file in prompts/, for example prompts/v1.txt
THINKING = "disabled"        # keep the same setting the evals were run with
VALID_CATEGORIES = ["Clinical", "Physiological", "Social", "Historical record", "Unclear"]

# Safety brake: if more than this many new terms show up, stop and ask.
# A sudden flood usually means a bug (wrong table, changed filter), not real new data.
MAX_NEW_TERMS = 100

BASE_DIR = Path(__file__).resolve().parent                   # the folder this file lives in
PROMPT_FILE = BASE_DIR / "prompts" / f"{PROMPT_VERSION}.txt"
SEED_FILE = BASE_DIR.parents[1] / "seeds" / "condition_classification.csv"

SEED_COLUMNS = [
    "condition_code", "condition_name", "condition_category", "reason",
    "needs_review", "source", "model", "prompt_version", "thinking",
]

TERMS_QUERY = """
    SELECT
        condition_code AS code,
        MIN(condition_name) AS description -- to ensure 1 description per code
    FROM synthea.2_silver.s_conditions
    WHERE condition_category IS NULL
        AND condition_code IS NOT NULL
        AND condition_name IS NOT NULL
    GROUP BY condition_code
    ORDER BY condition_code
"""


# ---------------------------------------------------------------------------
# Step 1: get the distinct terms from Databricks
# ---------------------------------------------------------------------------

def get_terms_from_databricks():
    """
    Connects to Databricks, runs TERMS_QUERY, and returns the result as a table
    (a pandas DataFrame) with two columns: code and description.
    The connection details come from the .env file, never from the code.
    """
    with sql.connect(
        server_hostname=os.getenv("DATABRICKS_HOST"),
        http_path=os.getenv("DATABRICKS_HTTP_PATH"),
        access_token=os.getenv("DATABRICKS_TOKEN"),
    ) as connection:
        with connection.cursor() as cursor:
            cursor.execute(TERMS_QUERY)
            rows = cursor.fetchall()
    return pd.DataFrame([row.asDict() for row in rows], columns=["code", "description"])


# ---------------------------------------------------------------------------
# Steps 2 and 3: read the seed, keep only the new terms
# ---------------------------------------------------------------------------

def load_seed():
    """
    Reads the seed CSV if it exists. If this is the very first run, returns an
    empty table with the right columns. dtype=str stops pandas from turning
    long condition codes into decimal numbers.
    """
    if SEED_FILE.exists():
        return pd.read_csv(SEED_FILE, dtype=str).fillna("")
    return pd.DataFrame(columns=SEED_COLUMNS)


def find_new_terms(terms, seed):
    """
    Compares the codes from Databricks with the codes already in the seed and
    returns only the ones that are missing. This is what makes the script
    incremental: terms that were classified before are never sent to Claude again,
    and any manual corrections you made in the seed are left alone.
    """
    already_done = set(seed["condition_code"])
    return terms[~terms["code"].isin(already_done)].reset_index(drop=True)


# ---------------------------------------------------------------------------
# Step 4: classify one term with Claude
# ---------------------------------------------------------------------------

def call_model(client, prompt, retries=3):
    """
    Sends one prompt to Claude and returns the text of the reply.
    If the call fails (network blip, rate limit), it waits and tries again,
    up to 3 times. Returns None if every attempt fails.
    """
    for attempt in range(retries):
        try:
            message = client.messages.create(
                model=MODEL,
                max_tokens=500,
                messages=[{"role": "user", "content": prompt}],
                thinking={"type": THINKING},
            )
            # A reply can contain several blocks; keep only the text blocks.
            return "".join(block.text for block in message.content if block.type == "text")
        except anthropic.APIError as error:
            print(f"  Attempt {attempt + 1} failed: {error}")
            time.sleep(2 ** attempt)   # wait 1s, then 2s, then 4s
    return None


def parse_output(text):
    """
    The prompt asks Claude to answer in JSON, like
        {"reasoning": "...", "category": "Clinical"}
    This finds the first { and the last } in the reply and turns that piece into
    a Python dictionary. Returns None if the reply is not valid JSON.
    """
    start, end = text.find("{"), text.rfind("}")
    if start == -1 or end == -1:
        return None
    try:
        return json.loads(text[start : end + 1])
    except json.JSONDecodeError:
        return None


def classify_term(client, template, code, description):
    """
    Classifies one condition term and returns one row, ready for the seed.
    - Puts the term into the prompt template.
    - Calls Claude and parses the answer.
    - If the answer is missing, broken, or not one of the allowed labels,
      the row becomes 'Unclear' and is flagged needs_review = Y,
      so nothing ever ends up blank in the seed.
    """
    prompt = template.replace("{name}", description)
    raw_reply = call_model(client, prompt)
    parsed = parse_output(raw_reply) if raw_reply else None

    is_valid = parsed is not None and parsed.get("category") in VALID_CATEGORIES
    category = parsed["category"] if is_valid else "Unclear"
    reason = parsed.get("reasoning", "") if parsed else "no valid output"
    needs_review = "Y" if (not is_valid or category == "Unclear") else "N"

    return {
        "condition_code": code,
        "condition_name": description,
        "condition_category": category,
        "reason": reason.replace("\n", " "),
        "needs_review": needs_review,
        "source": "model",
        "model": MODEL,
        "prompt_version": PROMPT_VERSION,
        "thinking": THINKING,
    }


# ---------------------------------------------------------------------------
# Step 5: save to the seed
# ---------------------------------------------------------------------------

def save_seed(seed, new_rows):
    """
    Adds the newly classified rows underneath the existing seed rows, sorts by
    code, and writes the CSV. Existing rows are never changed.
    Note: nothing is written until every new term has been classified, so a
    crash halfway through leaves the seed untouched (just rerun the script).
    """
    combined = pd.concat([seed, pd.DataFrame(new_rows)], ignore_index=True)
    combined = combined[SEED_COLUMNS].sort_values("condition_code")
    SEED_FILE.parent.mkdir(parents=True, exist_ok=True)
    combined.to_csv(SEED_FILE, index=False)
    return combined


# ---------------------------------------------------------------------------
# Putting it all together
# ---------------------------------------------------------------------------

def main():
    parser = argparse.ArgumentParser(description="Classify new condition terms with Claude.")
    parser.add_argument("--dry-run", action="store_true",
                        help="Show the new terms and stop. No API calls, nothing written.")
    parser.add_argument("--force", action="store_true",
                        help=f"Allow more than {MAX_NEW_TERMS} new terms in one run.")
    args = parser.parse_args()

    terms = get_terms_from_databricks()
    seed = load_seed()
    new_terms = find_new_terms(terms, seed)

    print(f"{len(terms)} distinct terms in Databricks, "
          f"{len(seed)} already in the seed, {len(new_terms)} new")

    if new_terms.empty:
        print("Nothing to classify.")
        return

    if args.dry_run:
        print("\nNew terms (dry run, nothing sent or written):")
        print(new_terms.to_string(index=False))
        return

    if len(new_terms) > MAX_NEW_TERMS and not args.force:
        print(f"\nThat is more than {MAX_NEW_TERMS} new terms, which looks unusual. "
              "Check the query and the table first, or rerun with --force.")
        return

    client = anthropic.Anthropic()          # reads ANTHROPIC_API_KEY from .env
    template = PROMPT_FILE.read_text()

    new_rows = []
    for position, term in enumerate(new_terms.itertuples(index=False), start=1):
        print(f"[{position}/{len(new_terms)}] {term.description}")
        new_rows.append(classify_term(client, template, term.code, term.description))

    combined = save_seed(seed, pd.DataFrame(new_rows).to_dict("records"))

    print(f"\nSaved {len(new_rows)} new rows to {SEED_FILE}")
    print(combined["condition_category"].value_counts().to_string())

    to_review = combined[combined["needs_review"] == "Y"]
    print(f"\nRows needing review: {len(to_review)}")
    if len(to_review):
        print(to_review[["condition_code", "condition_name", "condition_category"]].to_string(index=False))

    print("\nNext: review the rows above, commit the seed, then run `dbt seed` and `dbt build`.")


# This line means: only run main() when the file is run directly,
# not when a notebook imports it to use individual functions.
if __name__ == "__main__":
    main()