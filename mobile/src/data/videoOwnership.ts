export function isOwnedVideo(uri: string, folder: string): boolean {
  try {
    const file = new URL(uri),
      root = new URL(folder);
    if (
      file.protocol !== "file:" ||
      root.protocol !== "file:" ||
      file.host ||
      root.host ||
      file.search ||
      file.hash
    )
      return false;
    const path = decodeURIComponent(file.pathname),
      base = decodeURIComponent(root.pathname).replace(/\/+$/, "") + "/";
    if (path.split("/").some((part) => part === ".." || part === "."))
      return false;
    return path.startsWith(base) && path.length > base.length;
  } catch {
    return false;
  }
}
