{% test assert_matches_planted_fault(model, column_name, compare_model) %}

-- Fails for any claim where the detected value differs from the simulated answer key.
-- A NULL planted_fault means the claim should be 'Clean'.
SELECT
    m.claim_id AS model_claim_id,
    c.claim_id AS compare_claim_id,
    m.{{ column_name }},
    c.planted_fault
FROM {{ model }} AS m
FULL OUTER JOIN {{ compare_model }} AS c
    ON m.claim_id = c.claim_id
WHERE m.claim_id IS NULL
    OR c.claim_id IS NULL
    OR NOT (m.{{ column_name }} <=> COALESCE(c.planted_fault, 'Clean'))

{% endtest %}
