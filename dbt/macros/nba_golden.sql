{#
    Golden questions (plans/nba-staff-ae-project.md, Phase 5). Each test under
    tests/nba/golden/ answers one question from the marts in a one-row CTE named
    `answer`, then calls this macro, which compares every key of the test's
    meta.expected with the column of the same name and returns the keys that
    differ. The expected answers live only in tests/nba/golden/nba_golden_questions.yml,
    which cube/scripts/check_golden.py and nao/scripts/write_golden_tests.py read too.

    Numbers pass within meta.tolerance (default 0: counts are exact; rates are
    written at display precision with half a unit of tolerance). Strings must
    match exactly. An answer with no row fails; more than one row is an error.
#}
{% macro nba_golden_check() %}
    {%- set meta = model.config.meta -%}
    {%- set tolerance = meta.get('tolerance', {}) -%}
,

checks AS (
    {%- for key, expected in meta.expected.items() %}
    SELECT
        '{{ key }}' AS answer_key,
        {%- if expected is string %}
        '{{ expected | replace("'", "''") }}' AS expected,
        (SELECT {{ key }} FROM answer)::VARCHAR AS actual,
        (SELECT {{ key }} FROM answer) IS NOT DISTINCT FROM '{{ expected | replace("'", "''") }}' AS passed
        {%- else %}
        '{{ expected }}' AS expected,
        (SELECT {{ key }} FROM answer)::VARCHAR AS actual,
        ABS((SELECT {{ key }} FROM answer) - {{ expected }}) <= {{ tolerance.get(key, 0) }} AS passed
        {%- endif %}
    {%- if not loop.last %}
    UNION ALL
    {%- endif %}
    {%- endfor %}
)

SELECT
    answer_key,
    expected,
    actual
FROM
    checks
WHERE
    passed IS NOT TRUE
{% endmacro %}
