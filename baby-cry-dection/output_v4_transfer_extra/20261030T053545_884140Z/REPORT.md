# Cry detection training report

Selection used validation only; test reported after selection.

Selected: yamnet_prefix4_yamnet_logmel, epoch 2, parameters 34817.
Threshold selected on int8 validation: 0.605469.

Usable files: 432/432. Missing coverage: {'validation': ['901 - Silence'], 'test': ['901 - Silence', '903 - Baby laugh']}.

| Format | Precision | Recall | F1 | FPR |
| --- | ---: | ---: | ---: | ---: |
| keras | 0.6486 | 0.8276 | 0.7273 | 0.3421 |
| float32 | 0.6486 | 0.8276 | 0.7273 | 0.3421 |
| int8 | 0.6486 | 0.8276 | 0.7273 | 0.3421 |

## Deployment status

Diagnostic export only; no C header.
- Int8 validation cannot meet recall/precision/FPR operating constraints
- Validation/test lack semantic coverage; collect independent silence/laugh/noise/cry sources

## Figures

![data_distribution](plots/data_distribution.png)
![evaluation_float32](plots/evaluation_float32.png)
![evaluation_int8](plots/evaluation_int8.png)
![evaluation_keras](plots/evaluation_keras.png)
![model_comparison](plots/model_comparison.png)
![threshold_validation](plots/threshold_validation.png)
![yamnet_prefix4_yamnet_logmel_training](plots/yamnet_prefix4_yamnet_logmel_training.png)
![yamnet_prefix6_yamnet_logmel_training](plots/yamnet_prefix6_yamnet_logmel_training.png)

See train.log, *_history.csv, int8_validation_thresholds.csv, test_predictions_*.csv, misclassified_*.csv and subgroup_test_*.csv.
Filename-derived groups are a provenance heuristic. Collect independent recording sources; copying/clipping a recording cannot fill independent evaluation splits.
Threshold and feature extraction are part of the model contract. Update firmware DSP, window size, threshold and operator resolver together.
Per-window false-positive rate is not false alarms per hour. Validate complete continuous recordings separately.
