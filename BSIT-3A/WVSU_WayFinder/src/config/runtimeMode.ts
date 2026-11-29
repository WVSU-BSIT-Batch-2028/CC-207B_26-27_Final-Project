import { resolveAppMode } from "./mode";

export const appMode = resolveAppMode(import.meta.env.VITE_DEMO_MODE);
