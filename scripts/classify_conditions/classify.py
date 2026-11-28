import json
import time
from pathlib import Path

import anthropic
import pandas as pd
from dotenv import load_dotenv

load_dotenv()
client = anthropic.Anthropic()

MODEL = "claude-haiku-5-5"
PROMPT_VERSION = "v1"
THINKING = "disabled"
VALID = ["Clinical", "Physiological", "Social", "Historical record", "Unclear"]

BASE_DIR = Path(__file__).resolve().parent
INPUT = BASE_DIR / "input" / "conditions_to_classify.csv"
PROMPT = BASE_DIR / "prompts" / f"{PROMPT_VERSION}.txt"
SEED = BASE_DIR.parents[1] / "seeds" / "condition_classification.csv"
COLUMNS = ["condition_code", "condition_name", "condition_category", "reason",
           "needs_review", "source", "model", "prompt_version", "thinking"]


def call_model(prompt, retries=3):
    for attempt in range(retries):
        try:
            message = client.messages.create(
                model=MODEL,
                max_tokens=500,
                messages=[{"role": "user", "content": prompt}],
                thinking={"type": THINKING},
            )
            return "".join(b.text for b in message.content if b.type == "text")
        except anthropic.APIError as e:
            print(f"Attempt {attempt + 1} failed: {e}")
            time.sleep(2 ** attempt)
    return None


def parse_output(text):
    start, end = text.find("{"), text.rfind("}")
    if start == -1 or end == -1:
        return None
    try:
        return json.loads(text[start : end + 1])
    except json.JSONDecodeError:
        return None


def main():
    template = PROMPT.read_text()
    terms = pd.read_csv(INPUT, dtype=str).fillna("")
    if SEED.exists():
        existing = pd.read_csv(SEED, dtype=str).fillna("")
    else:
        existing = pd.DataFrame(columns=COLUMNS)

    done = set(existing["condition_code"])
    todo = terms[~terms["code"].isin(done)]
    print(f"{len(terms)} terms, {len(done)} already in seed, {len(todo)} to classify")

    rows = []
    for _, t in todo.iterrows():
        output = call_model(template.replace("{name}", t["description"]))
        parsed = parse_output(output) if output else None
        valid = parsed is not None and parsed.get("category") in VALID
        category = parsed["category"] if valid else "Unclear"
        reason = parsed.get("reasoning", "") if parsed else "no valid output"
        rows.append({
            "condition_code": t["code"],
            "condition_name": t["description"],
            "condition_category": category,
            "reason": reason.replace("\n", " "),
            "needs_review": "Y" if (not valid or category == "Unclear") else "N",
            "source": "model",
            "model": MODEL,
            "prompt_version": PROMPT_VERSION,
            "thinking": THINKING,
        })

    if rows:
        out = pd.concat([existing, pd.DataFrame(rows)], ignore_index=True)
        out = out[COLUMNS].sort_values("condition_code")
        SEED.parent.mkdir(parents=True, exist_ok=True)
        out.to_csv(SEED, index=False)

    final = pd.read_csv(SEED, dtype=str)
    print(final["condition_category"].value_counts())
    print(f"Rows needing review: {(final['needs_review'] == 'Y').sum()}")


if __name__ == "__main__":
    main()