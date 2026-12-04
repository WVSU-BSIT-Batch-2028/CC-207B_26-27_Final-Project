/** Returns trimmed `https://` URLs only (rejects `javascript:`, `data:`, `http:`, and invalid URLs). */
export function sanitizeHttpsUrl(raw?: string | null): string | undefined {
  const value = raw?.trim();
  if (!value) return undefined;
  try {
    const parsed = new URL(value);
    return parsed.protocol === "https:" ? value : undefined;
  } catch {
    return undefined;
  }
}
