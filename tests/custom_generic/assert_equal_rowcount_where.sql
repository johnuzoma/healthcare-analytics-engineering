{% test equal_rowcount_where(model, compare_model, compare_where) %}

-- Fails when the model's row count differs from the filtered row count of compare_model
SELECT
    m.row_count,
    c.row_count AS compare_row_count
FROM (SELECT COUNT(*) AS row_count FROM {{ model }}) AS m
CROSS JOIN (SELECT COUNT(*) AS row_count FROM {{ compare_model }} WHERE {{ compare_where }}) AS c
WHERE m.row_count <> c.row_count

{% endtest %}
