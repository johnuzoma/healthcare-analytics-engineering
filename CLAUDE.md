**Model naming conventions**

- Silver models should be prefixed with 's_'.
- Intermediate models should be prefixed with 'int_'.
- Gold models should be prefixed with 'dim_' (for dimensions) or 'fct_' (for facts).

**Model file locations**

- Silver model files should be in a subfolder with the name as the model file without 's_' within '2_silver' directory.
- Intermediate model files should be in '3_int' directory.
- Gold model files should be in 'facts' (for fact tables) or 'dimensions' (for dimension tables) subfolder within '4_gold' directory.

**YAML files**

- For silver/intermediate/gold, yaml files must contain concise descriptions, data types and data tests. Unit tests can be supplied where relevant.
- For silver models, yaml files should be in same subfolder as model file and should be named 'schema.yml'.
- For intermediate models, there is only 1 yaml file called 'schema.yml' in the '3_int' folder. New intermediate models or fields should be appended there. Changes to existing logic can also be updated in the yaml file.
- For gold models, there are only 2 yaml files: 'schema.yml' in facts subfolder and 'schema.yml' in dimensions subfolder. Follow same instructions for appends/updates in yamls for int models.
- For relationship tests, models on same layer should be related where relevant. The only exception should be intermediate <-> silver. E.g. On no account should a gold model be related with a silver model.