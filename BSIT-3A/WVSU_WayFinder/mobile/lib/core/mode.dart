enum AppMode { demo, live }

const appMode = bool.fromEnvironment('DEMO_MODE') ? AppMode.demo : AppMode.live;

String studentStorageKey(AppMode mode) => 'wf-${mode.name}-state-v1';
