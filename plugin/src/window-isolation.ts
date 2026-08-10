export type WindowIsolationStage =
  | "detached-from-parent"
  | "minimized-independently"
  | "restored-independently";

export interface IndependentWindowLike {
  isDestroyed(): boolean;
  on(event: "minimize" | "restore" | "closed", listener: () => void): this;
  removeListener(event: "minimize" | "restore" | "closed", listener: () => void): this;
  setParentWindow(parent: IndependentWindowLike | null): void;
}

export function installIndependentWindowBehavior(
  window: IndependentWindowLike,
  onStage: (stage: WindowIsolationStage) => void,
  onError: (error: unknown) => void,
): () => void {
  let active = true;

  const detach = (stage: WindowIsolationStage): void => {
    if (!active || window.isDestroyed()) return;
    try {
      window.setParentWindow(null);
      onStage(stage);
    } catch (error) {
      onError(error);
    }
  };
  const onMinimize = (): void => detach("minimized-independently");
  const onRestore = (): void => detach("restored-independently");
  const cleanup = (): void => {
    if (!active) return;
    active = false;
    window.removeListener("minimize", onMinimize);
    window.removeListener("restore", onRestore);
    window.removeListener("closed", cleanup);
  };

  detach("detached-from-parent");
  window.on("minimize", onMinimize);
  window.on("restore", onRestore);
  window.on("closed", cleanup);
  return cleanup;
}
