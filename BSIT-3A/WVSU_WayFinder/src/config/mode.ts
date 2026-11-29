export type AppMode = "demo" | "live";

export function resolveAppMode(value: string | undefined): AppMode {
  return value?.trim().toLowerCase() === "true" ? "demo" : "live";
}

export function studentStorageKey(mode: AppMode): string {
  return `wf-${mode}-state-v1`;
}
