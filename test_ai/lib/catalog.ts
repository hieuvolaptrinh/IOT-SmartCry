import { readFile, stat } from "node:fs/promises";
import path from "node:path";

export const root = path.resolve(process.cwd(), "..");
export const detectorRuns = {
  transfer: "baby-cry-dection/output_v4_transfer_extra/20261030T053545_884140Z",
  recall: "baby-cry-dection/output_v4_recall/20261030T050110_610697Z",
} as const;
export const emotionRun = "baby-emotion/output_v3_4class/20261029T173658_011411Z";
export async function jsonFile(relative: string) {
  return JSON.parse(await readFile(path.join(root, relative), "utf8"));
}

export async function getCatalog() {
  const detectors = await Promise.all(Object.entries(detectorRuns).map(async ([id, run]) => {
    const [config, metrics, deployment, data, sizes] = await Promise.all([
      jsonFile(`${run}/preprocessing_config.json`), jsonFile(`${run}/metrics.json`),
      jsonFile(`${run}/deployment_status.json`), jsonFile(`${run}/data_summary.json`),
      // Models intentionally remain external runtime files in the local repository.
      Promise.all(["model_int8.tflite", "model_float32.tflite"].map(async file => ({ file, bytes: (await stat(/* turbopackIgnore: true */ `${root}/${run}/${file}`)).size }))),
    ]);
    return { id, name: id === "transfer" ? "YAMNet Transfer + Extra Cry" : "DS-CNN Recall", run, config, metrics, deployment, data, sizes };
  }));
  const [config, metrics, deployment, data, sizes] = await Promise.all([
    jsonFile(`${emotionRun}/student_preprocessing_config.json`), jsonFile(`${emotionRun}/metrics.json`),
    jsonFile(`${emotionRun}/deployment_status.json`), jsonFile(`${emotionRun}/data_summary.json`),
    Promise.all(["emotion_student_int8.tflite", "emotion_student_float32.tflite"].map(async file => ({ file, bytes: (await stat(path.join(root, emotionRun, file))).size }))),
  ]);
  return { detectors, emotion: { name: "DS-CNN · 4 nhóm tiếng khóc", run: emotionRun, config, metrics, deployment, data, sizes }, maxSeconds: 60, maxBytes: 20 * 1024 * 1024 };
}
export type Catalog = Awaited<ReturnType<typeof getCatalog>>;
