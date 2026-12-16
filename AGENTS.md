# AGENTS.md: healthcare_analytics_engineering

Context for AI agents answering questions about this project. Column-level
meaning lives in the dbt docs (`schema.yml`, `docs` blocks). This file covers
only what the model can't make obvious: how tables relate, what the business
terms mean, and the traps.

Data is synthetic (Synthea). It contains no real patients.

## 1. What to query

| Model | Tier | Grain | Use for |
|---|---|---|---|
| `dim_journey` | n/a | 1 row per journey (`jny_id`) | Counting journeys; journey type, status, outcome, primary diagnosis |
| `fct_journey_events` | **Core** | 1 row per `jny_id` + `event_seq_no` | Event counts, cost, readmissions, journey timelines |
| `fct_journey_breakpoints` | Curated | 1 row per `jny_id` + `enc_id` + `breakpoint_type` | Gaps in care, lost to follow-up, careplans without follow-up |
| `dim_patient`, `dim_provider`, `dim_organization`, `dim_payer` | n/a | 1 row per `id` | Descriptive attributes |

- Query **gold only**. Never query bronze or silver.
- Prefer a **semantic layer metric** (section 4) over hand-written SQL whenever one exists.
- Core numbers are guaranteed by contracts and tests. Curated numbers are best-effort, so say so when you report them.

## 2. Join paths

```
dim_journey.jny_id      = fct_journey_events.jny_id
dim_journey.jny_id      = fct_journey_breakpoints.jny_id
dim_patient.id          = <fact>.patient_id
dim_provider.id         = <fact>.provider_id
dim_organization.id     = <fact>.organization_id
dim_payer.id            = <fact>.payer_id
```

- **Never join `fct_journey_events` directly to `fct_journey_breakpoints`.** Both are many rows per journey, so the join fans out. Aggregate each to `jny_id` first, or go through `dim_journey`.
- `enc_id` in events is the encounter that each child event (condition, medication and so on) belongs to.

## 3. Glossary

**Journey.** A patient's group of related encounters. Every non-follow-up encounter starts one, follow-ups join the previous journey, and journeys sharing a reason code within 180 days are merged. Count journeys from `dim_journey`, or with `COUNT(DISTINCT jny_id)`. Never count rows in a fact.

**Journey type (`jny_type`).** Acute, Chronic or Time-limited, from the primary condition's course. Without a primary condition: Preventive (all wellness encounters), Surgical (inpatient stay with a procedure) or Unclassified.

**Journey status vs outcome.** `jny_status` is Ongoing or Completed (whether the primary condition is open). `outcome_status` is Deceased (died within 30 days of journey end), Resolved, Ongoing or Not applicable. Don't confuse the two.

**Episode / recurrence.** `episode_number` is the patient's nth journey for the same primary condition. Values above 1 are recurrences. NULL means no primary condition (`primary_diagnosis = 'No diagnosis'`).

**Event.** One row in `fct_journey_events`: an encounter, or a condition, allergy, observation, imaging study, procedure, immunization, medication or careplan attached to an encounter. `is_encounter = 1` marks encounter rows.

**Event order.** Use `event_seq_no` (ordered by date, then `event_sort`, then time). Don't order by `event_start_date` alone, because many events share a date.

**30-day readmission (`is_readmission_within_30d`).** Set only on Inpatient events.
- `Y`: the stay began within 30 days of the patient's previous inpatient discharge (across all journeys).
- `N`: there was a previous stay, but more than 30 days earlier.
- `NA`: the patient's first inpatient stay, or not an Inpatient event.
- **Readmission rate = Y / (Y + N).** Exclude `NA` from the denominator.
- Note: this rate is the share of *repeat* inpatient stays that were readmissions. It is not the CMS index-admission definition.

**Admission within 10 days (`is_admission_within_10d`).** On non-Inpatient encounter rows: `Y` if an inpatient admission followed within 10 days. `NA` on child events and on Inpatient encounters.

**Breakpoint.** A point where a journey dropped off or slowed down. Every row in `fct_journey_breakpoints` is a breakpoint. Types:
- *Gap in care*: the patient returned within the same journey, but later than the threshold.
- *Lost to follow-up*: the journey is ongoing, the patient is alive, and there has been no encounter of any kind since the expected return date.
- *Careplan without follow-up*: an open or long-running careplan with no encounter within 90 days.

**Expected-return thresholds:** Chronic 365 days, Preventive 400, Acute and Surgical 90, everything else 180.

**As-of date.** "Overdue" is measured against the latest encounter date in the data, not today. Never compare to `CURRENT_DATE`.

## 4. Metrics (semantic layer)

| Metric | Definition | Source |
|---|---|---|
| `journey_count` | Distinct journeys | `dim_journey` |
| `recurrent_journeys` | Journeys with `episode_number > 1` | `dim_journey` |
| `recurrence_rate` | `recurrent_journeys / journey_count` | `dim_journey` |
| `deceased_journeys` | Journeys with `outcome_status = 'Deceased'` | `dim_journey` |
| `avg_journey_duration_days` | Average `duration_days` | `dim_journey` |
| `avg_days_to_first_treatment` | Average `days_to_first_treatment` (NULLs excluded; Clinical/Physiological journeys only) | `dim_journey` |
| `event_count` | Rows in events | `fct_journey_events` |
| `encounter_count` | Events where `is_encounter = 1` | `fct_journey_events` |
| `total_event_cost` | Sum of `cost` (NULLs ignored) | `fct_journey_events` |
| `inpatient_stays` | Events where `event_type = 'Inpatient'` | `fct_journey_events` |
| `readmissions_30d` | Inpatient events with flag `Y` | `fct_journey_events` |
| `readmission_eligible_stays` | Inpatient events with flag `Y` or `N` | `fct_journey_events` |
| `readmission_rate_30d` | `readmissions_30d / readmission_eligible_stays` | Core |
| `breakpoint_count` | Rows in breakpoints | `fct_journey_breakpoints` |
| `journeys_with_breakpoint` | Distinct `jny_id` in breakpoints | `fct_journey_breakpoints` |
| `breakpoint_journey_rate` | `journeys_with_breakpoint / journey_count` | Curated |
| `breakpoint_return_rate` | Breakpoints with `returned = 'Y'` / `breakpoint_count` | Curated |
| `avg_days_overdue` | Average `days_overdue` | Curated |

## 5. Traps

- Flags are **strings** (`'Y'`, `'N'`, `'NA'`), not booleans. `is_encounter` is an integer (0/1).
- `cost` is NULL where the source records none. Treat NULL as "unknown", not zero.
- In breakpoints, one encounter can trigger several breakpoint types, so `COUNT(*)` overstates patients and journeys. Use `COUNT(DISTINCT ...)`.
- The `*_changed` flags in breakpoints compare against a different "next encounter" per breakpoint type (same journey for Gap in care, any journey for Careplan without follow-up). Don't compare them across types.
- Any later encounter, including a wellness visit, counts as a return.
- Power BI holds equivalent DAX measures. If a semantic layer metric and a dashboard disagree, report both and flag it. Don't pick one silently.

## 6. When unsure

If a question can't be answered from these models and metrics, say so and
name what's missing. Don't guess a definition.