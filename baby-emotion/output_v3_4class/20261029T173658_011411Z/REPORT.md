# SmartCry training report

Model selection used validation only; test was evaluated after selection.

Selected candidate: **student_mfcc_hard**, feature=mfcc, parameters=4444, best epoch=32.

Usable recordings: 619 / 1593; split: {'train': 370, 'test': 125, 'validation': 124}.

## Validation selection

| Candidate | Epoch | Macro-F1 | Hard CE | Accepted |
| --- | ---: | ---: | ---: | --- |
| student_mfcc_hard | 32 | 0.4500 | 1.1788 | True |
| student_logmel_hard | 13 | 0.2586 | 1.3268 | False |

## Final test

| Format | Macro-F1 | Balanced accuracy | Accuracy |
| --- | ---: | ---: | ---: |
| student_keras | 0.5037 | 0.4908 | 0.6320 |
| student_tflite_float32 | 0.5037 | 0.4908 | 0.6320 |
| student_int8 | 0.5071 | 0.4940 | 0.6400 |

Majority-only test macro-F1: 0.1936.

## Export status

Validation gate passed; hardware validation is still required.

Four-class enum/alarm mapping and the selected DSP frontend must be updated together on ESP32.

## Figures

![Data](plots/data_distribution.png)
![Split](plots/split_distribution.png)
![Selected model formats](plots/model_comparison.png)
![Training student_mfcc_hard](plots/training_student_mfcc_hard.png)
![Recall student_mfcc_hard](plots/recall_student_mfcc_hard.png)
![Training student_logmel_hard](plots/training_student_logmel_hard.png)
![Recall student_logmel_hard](plots/recall_student_logmel_hard.png)
![Confusion student_keras](plots/confusion_student_keras.png)
![Class metrics student_keras](plots/per_class_student_keras.png)
![PR/ROC student_keras](plots/curves_student_keras.png)
![Confusion student_tflite_float32](plots/confusion_student_tflite_float32.png)
![Class metrics student_tflite_float32](plots/per_class_student_tflite_float32.png)
![PR/ROC student_tflite_float32](plots/curves_student_tflite_float32.png)
![Confusion student_int8](plots/confusion_student_int8.png)
![Class metrics student_int8](plots/per_class_student_int8.png)
![PR/ROC student_int8](plots/curves_student_int8.png)

## Files to inspect

- `train.log`: console log and errors.
- `*_history.csv`: epoch loss/F1/recall/prediction counts/learning rate.
- `test_predictions_*.csv` and `misclassified_*.csv`: individual test decisions and scores.
- `classification_report_*.csv`, `metrics.json`: test metrics and source-group intervals.
- `student_preprocessing_config.json`, `class_mapping.json`, `frontend_reference*`: deployment/DSP contract.

Filename-derived source groups are a provenance heuristic, not proof of child-independent evaluation.
