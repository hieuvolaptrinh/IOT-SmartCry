"""Regression checks against exported DSP fixtures and recorded model outputs."""
import csv
from pathlib import Path
import unittest
import numpy as np
import worker


class ContractTests(unittest.TestCase):
    def test_exported_frontend_parity(self):
        for run, is_emotion in [(worker.RUNS["transfer"],False),(worker.RUNS["recall"],False),(worker.EMOTION,True)]:
            with self.subTest(run=run.name, parent=run.parent.name):
                config=worker.load_json(run/("student_preprocessing_config.json" if is_emotion else "preprocessing_config.json"))
                pcm=np.fromfile(run/"frontend_reference.pcm",dtype="<i2").astype(np.float32)/32768
                actual=worker.features(pcm,config)
                expected=np.load(run/"frontend_reference_features.npy")
                np.testing.assert_allclose(actual,np.squeeze(expected,axis=0) if expected.ndim==4 else expected,atol=2e-4,rtol=2e-4)

    def test_detector_saved_test_prediction(self):
        run=worker.RUNS["transfer"]
        with (run/"test_predictions_int8.csv").open(encoding="utf-8") as handle:
            row=next(csv.DictReader(handle))
        audio,_=worker.librosa.load(worker.ROOT/"baby-cry-dection/data"/row["relative_path"],sr=16000,mono=True)
        output,_=worker.predict(worker.model(run,"int8"),worker.crop(audio,16000))
        self.assertAlmostEqual(float(output[0]),float(row["cry_score"]),delta=1/256)

    def test_emotion_saved_test_prediction(self):
        run=worker.EMOTION
        with (run/"test_predictions_student_int8.csv").open(encoding="utf-8") as handle:
            row=next(csv.DictReader(handle))
        audio,_=worker.librosa.load(worker.ROOT/"baby-emotion/dataset"/row["relative_path"],sr=16000,mono=True)
        output,_=worker.predict(worker.model(run,"int8",True),audio,True)
        expected=[float(row["probability_"+c]) for c in worker.model(run,"int8",True)[1]["classes"]]
        np.testing.assert_allclose(output,expected,atol=.005)
        self.assertAlmostEqual(float(output.sum()),1,places=6)

    def test_silence_threshold_and_padding(self):
        import tempfile
        with tempfile.TemporaryDirectory(dir=Path(__file__).parent.parent/".runtime-tmp") as temp:
            file=Path(temp)/"silent.wav"
            worker.sf.write(file,np.zeros(4000,dtype=np.float32),16000,subtype="PCM_16")
            result=worker.analyze({"path":str(file),"detector":"transfer","format":"int8","threshold":1.0})
            self.assertFalse(result["summary"]["cry"])
            self.assertIsNone(result["summary"]["emotion_scores"])
            self.assertEqual(result["windows"][0]["padded_samples"],12000)
            self.assertEqual(result["audio"]["samples"],4000)
            self.assertTrue(np.isfinite(result["audio"]["rms_dbfs"]))


if __name__=="__main__":
    unittest.main()
