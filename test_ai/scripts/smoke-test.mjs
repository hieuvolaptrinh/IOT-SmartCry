import assert from "node:assert/strict";
import test from "node:test";

const base = process.env.CRYSENSE_URL || "http://localhost:3000";

test("Catalog exposes real runs and their evaluation status", async () => {
  const response = await fetch(`${base}/api/models`);
  assert.equal(response.status, 200);
  const data = await response.json();
  assert.equal(data.detectors.length, 2);
  assert.equal(data.detectors[0].config.feature, "yamnet_logmel");
  assert.equal(data.detectors[0].deployment.validation_accepted, false);
  assert.equal(data.emotion.config.classes.length, 4);
});

test("Sample list and unknown sample", async () => {
  const response = await fetch(`${base}/api/samples`);
  const samples = await response.json();
  assert.equal(samples.length, 6);
  assert.ok(samples.every(s => s.split === "test" && !s.path));
  assert.equal((await fetch(`${base}/api/samples?id=../invalid`)).status, 404);
});

test("Analysis rejects missing upload and invalid model", async () => {
  const body = new FormData();
  assert.equal((await fetch(`${base}/api/analyze`, { method: "POST", body })).status, 400);
  body.set("file", new Blob(["not audio"]), "invalid.wav");
  body.set("detector", "unknown");
  assert.equal((await fetch(`${base}/api/analyze`, { method: "POST", body })).status, 400);
  body.set("detector", "transfer");body.set("format", "int8");body.set("threshold", "0.6");
  const response = await fetch(`${base}/api/analyze`, { method: "POST", body });
  assert.equal(response.status, 422);
  assert.match((await response.json()).error, /âm thanh/);
});

test("Real TFLite inference for both detectors and both formats", { timeout: 240_000 }, async () => {
  const sample = await (await fetch(`${base}/api/samples?id=belly_pain`)).blob();
  for (const [detector, format, threshold] of [["transfer", "int8", .60546875], ["transfer", "float32", .60546875], ["recall", "int8", .425], ["recall", "float32", .425]]) {
    const body = new FormData();
    body.set("file", sample, "belly_pain.wav");body.set("detector", detector);body.set("format", format);body.set("threshold", String(threshold));
    const response = await fetch(`${base}/api/analyze`, { method: "POST", body });
    const result = await response.json();
    assert.equal(response.status, 200, JSON.stringify(result));
    assert.equal(result.audio.sample_rate, 16000);
    assert.equal(result.windows.length, 5);
    assert.ok(result.windows.every(w => w.score >= 0 && w.score <= 1));
    assert.equal(result.models.detector.input.dtype, format === "int8" ? "int8" : "float32");
    assert.equal(result.models.detector.sha256.length, 64);
    assert.equal(result.spectrogram.length, 48);
    if (result.summary.emotion_scores) assert.ok(Math.abs(Object.values(result.summary.emotion_scores).reduce((a,b)=>a+b,0)-1) < .00001);
    console.log(`${detector}/${format}: ${result.summary.cry_windows}/5 positive; ${result.summary.emotion_class}; ${result.timing.total_ms} ms`);
  }
});
