export interface CameraFileName {
  brand: "gopro" | "dji";
  kind: "video" | "proxy" | "thumbnail" | "photo" | "spherical";
  fileExtension: string;
  number: number;
  chapter?: number;
  quality?: string;
  recordedAt?: string;
  suffix?: string;
  recordingKey: string;
}
export function parseCameraFileName(path: string): CameraFileName | null {
  const name = path.split(/[\\/]/).at(-1)?.toUpperCase() ?? "",
    dot = name.lastIndexOf(".");
  if (dot <= 0) return null;
  const stem = name.slice(0, dot),
    ext = name.slice(dot + 1);
  const photo = /^GOPR(\d{4})$/.exec(stem);
  if (photo && ext === "JPG")
    return {
      brand: "gopro",
      kind: "photo",
      fileExtension: ext,
      number: +photo[1],
      recordingKey: `gopro-${+photo[1]}`,
    };
  const go = /^G([XHML])(\d{2})(\d{4})$/.exec(stem);
  const goKinds: Record<string, CameraFileName["kind"]> = {
    MP4: "video",
    LRV: "proxy",
    THM: "thumbnail",
    "360": "spherical",
    "36P": "spherical",
  };
  if (go && goKinds[ext] && +go[2] >= 1 && +go[3] >= 1)
    return {
      brand: "gopro",
      kind: goKinds[ext],
      fileExtension: ext,
      quality: go[1],
      chapter: +go[2],
      number: +go[3],
      recordingKey: `gopro-${+go[3]}`,
    };
  const djiKinds: Record<string, CameraFileName["kind"]> = {
    MP4: "video",
    MOV: "video",
    LRF: "proxy",
    JPG: "photo",
    DNG: "photo",
  };
  if (!djiKinds[ext]) return null;
  const old = /^DJI_(\d{4})$/.exec(stem);
  if (old)
    return {
      brand: "dji",
      kind: djiKinds[ext],
      fileExtension: ext,
      number: +old[1],
      recordingKey: `dji-${+old[1]}`,
    };
  const dji = /^DJI_(\d{14})_(\d{4})_([A-Z]+)$/.exec(stem);
  if (!dji) return null;
  const t = dji[1],
    year = +t.slice(0, 4),
    month = +t.slice(4, 6),
    day = +t.slice(6, 8),
    hour = +t.slice(8, 10),
    minute = +t.slice(10, 12),
    second = +t.slice(12, 14);
  const date = new Date(0);
  date.setUTCFullYear(year, month - 1, day);
  date.setUTCHours(hour, minute, second, 0);
  if (
    month < 1 ||
    month > 12 ||
    day < 1 ||
    hour > 23 ||
    minute > 59 ||
    second > 59 ||
    date.getUTCMonth() !== month - 1 ||
    date.getUTCDate() !== day
  )
    return null;
  return {
    brand: "dji",
    kind: djiKinds[ext],
    fileExtension: ext,
    number: +dji[2],
    recordedAt: t,
    suffix: dji[3],
    recordingKey: `dji-${t}-${dji[2]}`,
  };
}
export function groupRecordings(names: readonly string[]) {
  const groups = new Map<string, { file: CameraFileName; name: string }[]>();
  for (const name of names) {
    const file = parseCameraFileName(name);
    if (file)
      groups.set(file.recordingKey, [
        ...(groups.get(file.recordingKey) ?? []),
        { file, name },
      ]);
  }
  return [...groups]
    .map(([key, files]) => {
      files.sort((a, b) => (a.file.chapter ?? 0) - (b.file.chapter ?? 0));
      return {
        key,
        videos: files
          .filter((x) => x.file.kind === "video" || x.file.kind === "spherical")
          .map((x) => x.name),
        proxies: files
          .filter((x) => x.file.kind === "proxy")
          .map((x) => x.name),
      };
    })
    .filter((g) => g.videos.length || g.proxies.length)
    .sort((a, b) => a.key.localeCompare(b.key));
}
