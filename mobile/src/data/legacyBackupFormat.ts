export function decodeLegacyBackupEnvelope(raw: string): unknown {
  const value: unknown = JSON.parse(raw);
  if (!value || typeof value !== "object")
    throw new Error("Invalid binary backup response.");
  const { header, content } = value as {
    header?: Record<string, unknown>;
    content?: Record<string, unknown>;
  };
  if (
    !header ||
    header.format !== 1 ||
    !content ||
    typeof header.createdAt !== "string" ||
    !Number.isFinite(Date.parse(header.createdAt)) ||
    typeof header.fingerprint !== "string" ||
    !/^[0-9a-f]{1,16}$/.test(header.fingerprint)
  )
    throw new Error("Unsupported or invalid binary backup header.");
  for (const key of ["players", "teams", "matches"]) {
    const count = header[key],
      values = content[key];
    if (
      !Number.isSafeInteger(count) ||
      Number(count) < 0 ||
      !Array.isArray(values) ||
      values.length !== count
    )
      throw new Error("Backup record counts do not match.");
  }
  return content;
}
