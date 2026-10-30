# Cry detection training report

Selection used validation only; test reported after selection.

Selected: ds_cnn_logmel_s42, epoch 4, parameters 4297.
Threshold selected on int8 validation: 0.425000.

Usable files: 432/432. Missing coverage: {'validation': ['901 - Silence'], 'test': ['901 - Silence', '903 - Baby laugh']}.

| Format | Precision | Recall | F1 | FPR |
| --- | ---: | ---: | ---: | ---: |
| keras | 0.7143 | 0.5172 | 0.6000 | 0.1579 |
| float32 | 0.7143 | 0.5172 | 0.6000 | 0.1579 |
| int8 | 0.7143 | 0.5172 | 0.6000 | 0.1579 |

## Deployment status

Diagnostic export only; no C header.
- Int8 validation cannot meet recall/precision/FPR operating constraints
- Validation/test lack semantic coverage; collect independent silence/laugh/noise/cry sources

## Figures

![data_distribution](plots/data_distribution.png)
![ds_cnn_logmel_s2026_training](plots/ds_cnn_logmel_s2026_training.png)
![ds_cnn_logmel_s42_training](plots/ds_cnn_logmel_s42_training.png)
![ds_cnn_mfcc_s2026_training](plots/ds_cnn_mfcc_s2026_training.png)
![ds_cnn_mfcc_s42_training](plots/ds_cnn_mfcc_s42_training.png)
![evaluation_float32](plots/evaluation_float32.png)
![evaluation_int8](plots/evaluation_int8.png)
![evaluation_keras](plots/evaluation_keras.png)
![model_comparison](plots/model_comparison.png)
![threshold_validation](plots/threshold_validation.png)
![tiny_cnn_logmel_s2026_training](plots/tiny_cnn_logmel_s2026_training.png)
![tiny_cnn_logmel_s42_training](plots/tiny_cnn_logmel_s42_training.png)
![tiny_cnn_mfcc_s2026_training](plots/tiny_cnn_mfcc_s2026_training.png)
![tiny_cnn_mfcc_s42_training](plots/tiny_cnn_mfcc_s42_training.png)

See train.log, *_history.csv, int8_validation_thresholds.csv, test_predictions_*.csv, misclassified_*.csv and subgroup_test_*.csv.
Filename-derived groups are a provenance heuristic. Collect independent recording sources; copying/clipping a recording cannot fill independent evaluation splits.
Threshold and feature extraction are part of the model contract. Update firmware DSP, window size, threshold and operator resolver together.
Per-window false-positive rate is not false alarms per hour. Validate complete continuous recordings separately.
