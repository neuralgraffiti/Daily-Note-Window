import {
  Notice,
  Plugin,
  TFile,
  WorkspaceLeaf,
  moment,
  normalizePath,
  setIcon,
} from "obsidian";
import { chmodSync, existsSync, lstatSync, mkdirSync, unlinkSync, writeFileSync } from "node:fs";
import { createConnection, createServer, type Server } from "node:net";
import { join } from "node:path";
import {
  installIndependentWindowBehavior,
  type IndependentWindowLike,
} from "./window-isolation.js";
import { shortcutWindowAction } from "./window-policy.js";
import { WindowPresentation } from "./window-presentation.js";

declare const require: NodeRequire;

const USER_ID = process.getuid?.();
if (USER_ID === undefined) throw new Error("Daily Note Window requires a local Unix user ID");
const RUNTIME_DIR = `/tmp/com.nar.daily-note-window-${USER_ID}`;
const SOCKET_PATH = join(RUNTIME_DIR, "command.sock");
const MAX_COMMAND_BYTES = 1024;

function ensurePrivateRuntimeDirectory(): void {
  if (!existsSync(RUNTIME_DIR)) mkdirSync(RUNTIME_DIR, { mode: 0o700 });
  const directory = lstatSync(RUNTIME_DIR);
  if (!directory.isDirectory() || directory.isSymbolicLink()
    || directory.uid !== USER_ID || (directory.mode & 0o7777) !== 0o700) {
    throw new Error("Daily Note Window runtime directory is not private to this user");
  }
}

function writeDiagnostic(name: string, data: unknown): void {
  try {
    ensurePrivateRuntimeDirectory();
    const path = join(RUNTIME_DIR, name);
    if (existsSync(path)) {
      const current = lstatSync(path);
      if (!current.isFile() || current.uid !== USER_ID || current.nlink !== 1) return;
    }
    writeFileSync(path, `${JSON.stringify(data, null, 2)}\n`, { mode: 0o600, flag: "w" });
    chmodSync(path, 0o600);
  } catch {
    // Diagnostics must never affect window behavior.
  }
}
const BODY_CLASS = "daily-note-window-v2-popout";
const TOOLBAR_CLASS = "daily-note-window-v2-toolbar";
const makeMoment = moment as unknown as (
  input?: import("moment").MomentInput,
) => import("moment").Moment;

interface DailyNoteConfiguration {
  folder: string;
  format: string;
  template: string;
}

interface PluginState {
  pinned: boolean;
  theme: "light" | "dark";
}

interface ElectronWindowLike extends IndependentWindowLike {
  readonly id: number;
  close(): void;
  focus(): void;
  getBounds(): { x: number; y: number; width: number; height: number };
  getTitle(): string;
  isDestroyed(): boolean;
  isFocused(): boolean;
  isAlwaysOnTop(): boolean;
  hide(): void;
  isMinimized(): boolean;
  isVisibleOnAllWorkspaces(): boolean;
  moveTop(): void;
  restore(): void;
  setAlwaysOnTop(flag: boolean, level?: string): void;
  setVisibleOnAllWorkspaces(
    visible: boolean,
    options?: { visibleOnFullScreen?: boolean; skipTransformProcessType?: boolean },
  ): void;
  isVisible(): boolean;
  show(): void;
  showInactive(): void;
}

const DEFAULT_CONFIGURATION: DailyNoteConfiguration = {
  folder: "",
  format: "YYYY-MM-DD",
  template: "",
};

const DEFAULT_STATE: PluginState = {
  pinned: true,
  theme: "light",
};

export default class DailyNoteWindowV2Plugin extends Plugin {
  private endpoint?: Server;
  private socketInode?: number;
  private popoutLeaf?: WorkspaceLeaf;
  private activeDate = makeMoment().startOf("day");
  private state: PluginState = DEFAULT_STATE;
  private workspaceReleaseTimer?: ReturnType<typeof setTimeout>;
  private activationGeneration = 0;
  private isolatedWindowID?: number;
  private clearWindowIsolation?: () => void;
  private readonly presentation = new WindowPresentation<
    { date: import("moment").Moment; summonToCurrentSpace: boolean }, TFile, WorkspaceLeaf
  >({
    ensureNote: ({ date }) => this.ensureDailyNote(date),
    ensureLeaf: (file, isCurrent) => this.ensurePopoutLeaf(file, isCurrent),
    revealInactive: (leaf, { summonToCurrentSpace }) =>
      this.revealPopout(leaf.view.containerEl.win, false, summonToCurrentSpace),
    openFile: (leaf, file) => leaf.openFile(file, { active: false }),
    focusEditor: (leaf, _file, { date, summonToCurrentSpace }, isCurrent) => {
      const win = leaf.view.containerEl.win;
      win.document.title = `Daily Note · ${date.format("MMM D")}`;
      this.installToolbar(win);
      this.applyLocalTheme(win);
      this.applyPinnedState(win, false);
      if (!isCurrent()) return;
      this.focusOnlyPopout(win, summonToCurrentSpace, () => {
        if (!isCurrent() || !leaf.view.containerEl.isConnected) return;
        const electronWindow = this.electronWindowFor(win);
        if (!electronWindow?.isFocused()) return;
        const view = leaf.view;
        if (view.getViewType() === "markdown" && "editor" in view) {
          (view as import("obsidian").MarkdownView).editor?.focus();
        }
      });
      if (!isCurrent()) return;
      this.app.workspace.setActiveLeaf(leaf, { focus: true });
      const view = leaf.view;
      if (view.getViewType() === "markdown" && "editor" in view) {
        (view as import("obsidian").MarkdownView).editor?.focus();
      }
    },
    hide: () => this.hideDailyNoteWindows(),
  });

  async onload(): Promise<void> {
    this.state = Object.assign({}, DEFAULT_STATE, await this.loadData());

    this.addCommand({
      id: "show-window",
      name: "Show Daily Note Window V2",
      callback: () => void this.showDate(this.activeDate, true),
    });

    this.app.workspace.onLayoutReady(() => {
      void this.startEndpoint();
    });
  }

  onunload(): void {
    this.presentation.invalidate();
    ++this.activationGeneration;
    if (this.workspaceReleaseTimer) clearTimeout(this.workspaceReleaseTimer);
    this.clearWindowIsolation?.();
    this.endpoint?.close();
    if (this.socketInode !== undefined) {
      try {
        const current = lstatSync(SOCKET_PATH);
        if (current.isSocket() && current.ino === this.socketInode && current.uid === USER_ID) {
          unlinkSync(SOCKET_PATH);
        }
      } catch (error) {
        if (existsSync(SOCKET_PATH)) console.warn("[daily-note-window-v2] Could not remove socket", error);
      }
    }
    this.cleanupPopoutDocument();
  }

  private async startEndpoint(): Promise<void> {
    try {
      ensurePrivateRuntimeDirectory();
      if (existsSync(SOCKET_PATH)) {
        const current = lstatSync(SOCKET_PATH);
        if (!current.isSocket() || current.uid !== USER_ID) {
          throw new Error("Endpoint path is not a socket owned by this user");
        }
        if (await this.socketIsLive()) {
          console.warn("[daily-note-window-v2] Endpoint already owned by another Vault window");
          new Notice("Daily Note Window V2 is already connected to another Vault.");
          return;
        }
        // The private directory prevents other users from replacing the stale endpoint.
        unlinkSync(SOCKET_PATH);
      }

      const server = createServer((socket) => {
        socket.setEncoding("utf8");
        socket.setTimeout(5000, () => socket.destroy());
        let buffer = "";
        socket.on("data", (chunk: string) => {
          buffer += chunk;
          if (Buffer.byteLength(buffer, "utf8") > MAX_COMMAND_BYTES) {
            socket.destroy();
            return;
          }
          const lines = buffer.split("\n");
          buffer = lines.pop() ?? "";
          if (lines.length > 0) {
            this.handleEndpointMessage(lines[0]);
            socket.end();
          }
        });
      });
      server.on("error", (error) => {
        console.error("[daily-note-window-v2] Endpoint error", error);
      });
      server.listen(SOCKET_PATH, () => {
        try {
          chmodSync(SOCKET_PATH, 0o600);
          this.socketInode = lstatSync(SOCKET_PATH).ino;
        } catch (error) {
          console.error("[daily-note-window-v2] Could not secure endpoint", error);
          server.close();
        }
      });
      this.endpoint = server;
    } catch (error) {
      console.error("[daily-note-window-v2] Could not start private endpoint", error);
    }
  }

  private socketIsLive(): Promise<boolean> {
    if (!existsSync(SOCKET_PATH)) return Promise.resolve(false);
    return new Promise((resolve) => {
      const client = createConnection(SOCKET_PATH);
      const finish = (live: boolean) => {
        client.removeAllListeners();
        client.destroy();
        resolve(live);
      };
      client.once("connect", () => finish(true));
      client.once("error", () => finish(false));
      client.setTimeout(250, () => finish(false));
    });
  }

  private handleEndpointMessage(raw: string): void {
    try {
      const message: unknown = JSON.parse(raw);
      if (!message || typeof message !== "object" || !("action" in message)) return;
      if (message.action === "show") void this.showDate(this.activeDate, true);
      if (message.action === "toggle") void this.toggleWindow();
    } catch (error) {
      console.warn("[daily-note-window-v2] Ignored malformed command", error);
    }
  }

  private async toggleWindow(): Promise<void> {
    const leaf = this.findManagedPopoutLeaf();
    if (leaf) {
      this.popoutLeaf = leaf;
      const action = shortcutWindowAction(this.hasFocusedDailyNoteWindow());
      if (action === "hide") {
        this.presentation.hide();
        return;
      }
    }
    if (this.presentation.isPending) {
      this.presentation.hide();
      return;
    }
    await this.showDate(this.activeDate, true);
  }

  private hasFocusedDailyNoteWindow(): boolean {
    try {
      const remote = require("@electron/remote") as {
        BrowserWindow: { getAllWindows(): ElectronWindowLike[] };
      };
      return remote.BrowserWindow.getAllWindows().some((candidate) =>
        !candidate.isDestroyed()
        && this.isDedicatedElectronWindow(candidate)
        && candidate.isFocused()
      );
    } catch (error) {
      console.warn("[daily-note-window-v2] Could not inspect dedicated window focus", error);
      return false;
    }
  }

  private hideDailyNoteWindows(): void {
    ++this.activationGeneration;
    if (this.workspaceReleaseTimer) {
      clearTimeout(this.workspaceReleaseTimer);
      this.workspaceReleaseTimer = undefined;
    }
    try {
      const remote = require("@electron/remote") as {
        BrowserWindow: { getAllWindows(): ElectronWindowLike[] };
      };
      const dedicatedWindows = remote.BrowserWindow.getAllWindows().filter((candidate) =>
        !candidate.isDestroyed() && this.isDedicatedElectronWindow(candidate)
      );
      for (const candidate of dedicatedWindows) {
        if (candidate.isVisibleOnAllWorkspaces()) {
          candidate.setVisibleOnAllWorkspaces(false, {
            visibleOnFullScreen: true,
            skipTransformProcessType: true,
          });
        }
        candidate.hide();
      }
      this.writeWindowState("hidden", dedicatedWindows[0] ?? null);
    } catch (error) {
      console.warn("[daily-note-window-v2] Could not hide dedicated windows", error);
    }
  }

  private findManagedPopoutLeaf(): WorkspaceLeaf | undefined {
    if (this.popoutLeaf) {
      const win = this.popoutLeaf.view.containerEl.win;
      if (!win.closed && this.popoutLeaf.view.containerEl.isConnected) return this.popoutLeaf;
    }

    let restoredLeaf: WorkspaceLeaf | undefined;
    this.app.workspace.iterateAllLeaves((leaf) => {
      if (restoredLeaf || leaf.view.containerEl.win === window) return;
      const doc = leaf.view.containerEl.win.document;
      if (doc.body.classList.contains(BODY_CLASS)
        || doc.querySelector(`.${TOOLBAR_CLASS}`) !== null
        || doc.title.startsWith("Daily Note ·")) {
        restoredLeaf = leaf;
      }
    });
    return restoredLeaf;
  }

  private async showDate(date: import("moment").Moment, summonToCurrentSpace = false): Promise<void> {
    this.activeDate = date.clone().startOf("day");
    await this.presentation.show({ date: this.activeDate, summonToCurrentSpace });
  }

  private async ensurePopoutLeaf(file: TFile, isCurrent: () => boolean): Promise<WorkspaceLeaf> {
    if (this.popoutLeaf) {
      const win = this.popoutLeaf.view.containerEl.win;
      if (!win.closed && this.popoutLeaf.view.containerEl.isConnected) return this.popoutLeaf;
    }

    const matchingLeaves: Array<{ leaf: WorkspaceLeaf; managed: boolean }> = [];
    this.app.workspace.iterateAllLeaves((leaf) => {
      if (leaf.view.containerEl.win === window) return;
      if (leaf.view.getViewType() !== "markdown" || !("file" in leaf.view)) return;
      if (leaf.view.file !== file) return;
      const doc = leaf.view.containerEl.win.document;
      const isManaged = doc.body.classList.contains(BODY_CLASS)
        || doc.querySelector(`.${TOOLBAR_CLASS}`) !== null
        || doc.title.startsWith("Daily Note ·");
      matchingLeaves.push({ leaf, managed: isManaged });
    });
    const restoredLeaf = (matchingLeaves.find((entry) => entry.managed) ?? matchingLeaves[0])?.leaf;
    if (restoredLeaf) {
      this.popoutLeaf = restoredLeaf;
      return restoredLeaf;
    }

    const leaf = this.app.workspace.openPopoutLeaf({
      size: { width: 612, height: 780 },
    });
    this.popoutLeaf = leaf;
    if (!isCurrent()) this.hideDailyNoteWindows();
    return leaf;
  }

  private async dailyNoteConfiguration(): Promise<DailyNoteConfiguration> {
    const configPath = normalizePath(`${this.app.vault.configDir}/daily-notes.json`);
    try {
      if (!(await this.app.vault.adapter.exists(configPath))) return DEFAULT_CONFIGURATION;
      const parsed = JSON.parse(await this.app.vault.adapter.read(configPath)) as Partial<DailyNoteConfiguration>;
      return {
        folder: typeof parsed.folder === "string" ? parsed.folder : "",
        format: typeof parsed.format === "string" && parsed.format ? parsed.format : "YYYY-MM-DD",
        template: typeof parsed.template === "string" ? parsed.template : "",
      };
    } catch (error) {
      console.error("[daily-note-window-v2] Could not read Daily Notes settings", error);
      return DEFAULT_CONFIGURATION;
    }
  }

  private async ensureDailyNote(date: import("moment").Moment): Promise<TFile> {
    const configuration = await this.dailyNoteConfiguration();
    const title = date.format(configuration.format);
    const notePath = normalizePath(
      configuration.folder ? `${configuration.folder}/${title}.md` : `${title}.md`,
    );
    const existing = this.app.vault.getAbstractFileByPath(notePath);
    if (existing instanceof TFile) return existing;

    await this.ensureFolder(notePath);
    const template = await this.templateContent(configuration.template, date);
    try {
      return await this.app.vault.create(notePath, template);
    } catch (error) {
      const concurrent = this.app.vault.getAbstractFileByPath(notePath);
      if (concurrent instanceof TFile) return concurrent;
      throw error;
    }
  }

  private async ensureFolder(notePath: string): Promise<void> {
    const parts = notePath.split("/").slice(0, -1);
    let current = "";
    for (const part of parts) {
      current = normalizePath(current ? `${current}/${part}` : part);
      if (!this.app.vault.getAbstractFileByPath(current)) {
        await this.app.vault.createFolder(current);
      }
    }
  }

  private async templateContent(templatePath: string, date: import("moment").Moment): Promise<string> {
    if (!templatePath) return "";
    const candidates = [normalizePath(templatePath)];
    if (!templatePath.toLowerCase().endsWith(".md")) candidates.push(normalizePath(`${templatePath}.md`));
    const templateFile = candidates
      .map((candidate) => this.app.vault.getAbstractFileByPath(candidate))
      .find((candidate): candidate is TFile => candidate instanceof TFile);
    if (!templateFile) return "";

    const source = await this.app.vault.read(templateFile);
    return source
      .replace(/\{\{date:([^}]+)}}/g, (_match, format: string) => date.format(format))
      .replaceAll("{{date}}", date.format("YYYY-MM-DD"))
      .replaceAll("{{time}}", makeMoment().format("HH:mm"));
  }

  private installToolbar(win: Window): void {
    const doc = win.document;
    doc.body.classList.add(BODY_CLASS);
    doc.querySelector(`.${TOOLBAR_CLASS}`)?.remove();

    const toolbar = doc.createElement("div");
    toolbar.className = TOOLBAR_CLASS;

    const leading = doc.createElement("div");
    leading.className = "dnw-leading";
    const dateNavigation = doc.createElement("div");
    dateNavigation.className = "dnw-date-navigation";
    const previous = this.iconButton(
      doc,
      "chevron-left",
      "Previous day",
      () => void this.showDate(this.activeDate.clone().subtract(1, "day")),
    );
    const next = this.iconButton(
      doc,
      "chevron-right",
      "Next day",
      () => void this.showDate(this.activeDate.clone().add(1, "day")),
    );

    const dateButton = doc.createElement("button");
    dateButton.className = "dnw-date";
    dateButton.type = "button";
    dateButton.title = this.activeDate.isSame(makeMoment(), "day") ? "Today" : "Go to today";
    const label = doc.createElement("span");
    const context = this.dateContextLabel(this.activeDate);
    label.textContent = `${context}  ·  ${this.activeDate.format("MMM D")}`;
    dateButton.append(label);
    dateButton.addEventListener("click", () => void this.showDate(makeMoment()));
    dateNavigation.append(previous, dateButton, next);

    const actions = doc.createElement("div");
    actions.className = "dnw-actions";
    const theme = this.iconButton(doc, "sun", "Toggle light and dark theme", () => void this.toggleLocalTheme(win));
    theme.classList.add("dnw-theme");
    const pin = this.iconButton(doc, "pin", "Keep on top", () => void this.togglePinned(win));
    pin.classList.add("dnw-pin");
    pin.classList.toggle("is-active", this.state.pinned);
    const openMain = this.iconButton(doc, "arrow-up-right", "Open in main Obsidian window", () => {
      void this.openCurrentFileInMainWindow();
    });
    actions.append(theme, pin, openMain);

    toolbar.append(leading, dateNavigation, actions);
    doc.body.prepend(toolbar);
  }

  private dateContextLabel(date: import("moment").Moment): string {
    const today = makeMoment().startOf("day");
    if (date.isSame(today, "day")) return "Today";
    if (date.isSame(today.clone().subtract(1, "day"), "day")) return "Yesterday";
    if (date.isSame(today.clone().add(1, "day"), "day")) return "Tomorrow";
    return "Daily note";
  }

  private iconButton(doc: Document, icon: string, title: string, action: () => void): HTMLButtonElement {
    const button = doc.createElement("button");
    button.type = "button";
    button.title = title;
    button.setAttribute("aria-label", title);
    setIcon(button, icon);
    button.addEventListener("click", action);
    return button;
  }

  private async openCurrentFileInMainWindow(): Promise<void> {
    const file = await this.ensureDailyNote(this.activeDate);
    let mainLeaf: WorkspaceLeaf | undefined;
    let existingLeaf: WorkspaceLeaf | undefined;
    this.app.workspace.iterateAllLeaves((leaf) => {
      if (leaf.view.containerEl.win !== window) return;
      if (!mainLeaf) mainLeaf = leaf;
      if (leaf.view.getViewType() === "markdown" && "file" in leaf.view && leaf.view.file === file) {
        existingLeaf = leaf;
      }
    });
    if (existingLeaf) {
      this.app.workspace.setActiveLeaf(existingLeaf, { focus: true });
      window.focus();
      return;
    }
    if (mainLeaf) this.app.workspace.setActiveLeaf(mainLeaf, { focus: false });
    const leaf = this.app.workspace.getLeaf("tab");
    await leaf.openFile(file, { active: true });
    this.app.workspace.setActiveLeaf(leaf, { focus: true });
    window.focus();
  }

  private async toggleLocalTheme(win: Window): Promise<void> {
    this.state.theme = this.state.theme === "light" ? "dark" : "light";
    await this.saveData(this.state);
    this.applyLocalTheme(win);
    const themeButton = win.document.querySelector<HTMLButtonElement>(".dnw-theme");
    if (themeButton) setIcon(themeButton, this.state.theme === "light" ? "sun" : "moon");
  }

  private applyLocalTheme(win: Window): void {
    win.document.body.classList.toggle("theme-light", this.state.theme === "light");
    win.document.body.classList.toggle("theme-dark", this.state.theme === "dark");
  }

  private async togglePinned(win: Window): Promise<void> {
    const next = !this.state.pinned;
    if (!this.applyPinnedState(win, true, next)) return;
    this.state.pinned = next;
    await this.saveData(this.state);
    win.document.querySelector(".dnw-pin")?.classList.toggle("is-active", next);
  }

  private applyPinnedState(win: Window, notifyOnFailure: boolean, desired = this.state.pinned): boolean {
    const electronWindow = this.electronWindowFor(win);
    if (!electronWindow) {
      win.document.querySelector(".dnw-pin")?.classList.remove("is-active");
      if (notifyOnFailure) new Notice("Could not control whether this window stays on top in the current Obsidian session.");
      return false;
    }
    electronWindow.setAlwaysOnTop(desired, "floating");
    const applied = electronWindow.isAlwaysOnTop() === desired;
    win.document.querySelector(".dnw-pin")?.classList.toggle("is-active", applied && desired);
    return applied;
  }

  private focusOnlyPopout(win: Window, summonToCurrentSpace: boolean, focusEditor: () => void): void {
    this.revealPopout(win, true, summonToCurrentSpace, focusEditor);
  }

  private revealPopout(win: Window, focus: boolean, summonToCurrentSpace: boolean, focusEditor?: () => void): void {
    if (focus) ++this.activationGeneration;
    const electronWindow = this.electronWindowFor(win);
    if (electronWindow) {
      this.ensureIndependentWindow(electronWindow);
      if (summonToCurrentSpace) {
        electronWindow.setVisibleOnAllWorkspaces(true, {
          visibleOnFullScreen: true,
          skipTransformProcessType: true,
        });
      }
      if (electronWindow.isMinimized()) electronWindow.restore();
      if (focus) {
        electronWindow.show();
        electronWindow.focus();
        electronWindow.moveTop();
      } else {
        electronWindow.showInactive();
      }
      this.writeWindowState("revealed", electronWindow);
      this.closeDuplicateElectronWindows(electronWindow);
      if (focus) {
        if (summonToCurrentSpace) this.releaseWindowIntoCurrentSpace(electronWindow.id, focusEditor);
        else this.finishWindowActivation(electronWindow.id, focusEditor);
      }
      return;
    }
    if (focus) {
      win.focus();
      focusEditor?.();
    }
  }

  private ensureIndependentWindow(electronWindow: ElectronWindowLike): void {
    if (this.isolatedWindowID === electronWindow.id) {
      try {
        electronWindow.setParentWindow(null);
      } catch (error) {
        console.warn(
          "[daily-note-window-v2] Could not reassert independent window behavior",
          error,
        );
      }
      return;
    }
    this.clearWindowIsolation?.();
    this.isolatedWindowID = electronWindow.id;
    const cleanup = installIndependentWindowBehavior(
      electronWindow,
      (stage) => this.writeWindowState(stage, electronWindow),
      (error) => console.warn(
        "[daily-note-window-v2] Could not preserve independent window behavior",
        error,
      ),
    );
    this.clearWindowIsolation = () => {
      cleanup();
      this.isolatedWindowID = undefined;
      this.clearWindowIsolation = undefined;
    };
  }

  private releaseWindowIntoCurrentSpace(windowID: number, focusEditor?: () => void): void {
    if (this.workspaceReleaseTimer) clearTimeout(this.workspaceReleaseTimer);
    const generation = this.activationGeneration;
    this.workspaceReleaseTimer = setTimeout(() => {
      if (generation !== this.activationGeneration) return;
      this.workspaceReleaseTimer = undefined;
      try {
        const remote = require("@electron/remote") as {
          BrowserWindow: { fromId(id: number): ElectronWindowLike | null };
        };
        const electronWindow = remote.BrowserWindow.fromId(windowID);
        if (!electronWindow || electronWindow.isDestroyed() || !electronWindow.isVisible()) return;
        const wasFocused = electronWindow.isFocused();
        electronWindow.setVisibleOnAllWorkspaces(false, {
          visibleOnFullScreen: true,
          skipTransformProcessType: true,
        });
        electronWindow.moveTop();
        if (wasFocused) electronWindow.focus();
        this.writeWindowState("bound-to-current-space", electronWindow);
        this.finishWindowActivation(windowID, focusEditor);
      } catch (error) {
        console.warn("[daily-note-window-v2] Could not bind window to current Space", error);
      }
    }, 240);
  }

  private finishWindowActivation(windowID: number, focusEditor?: () => void): void {
    const generation = this.activationGeneration;
    setTimeout(() => {
      if (generation !== this.activationGeneration) return;
      try {
        const remote = require("@electron/remote") as {
          BrowserWindow: { fromId(id: number): ElectronWindowLike | null };
        };
        const electronWindow = remote.BrowserWindow.fromId(windowID);
        if (!electronWindow || electronWindow.isDestroyed()) return;
        this.ensureIndependentWindow(electronWindow);
        electronWindow.setParentWindow(null);
        this.writeWindowState("ready-and-independent", electronWindow);
        focusEditor?.();
      } catch (error) {
        console.warn("[daily-note-window-v2] Could not finalize independent window behavior", error);
      }
    }, 0);
  }

  private writeWindowState(stage: string, electronWindow: ElectronWindowLike | null): void {
    try {
      writeDiagnostic("window-state.json", {
        stage,
        window: electronWindow && !electronWindow.isDestroyed() ? {
          id: electronWindow.id,
          bounds: electronWindow.getBounds(),
          alwaysOnTop: electronWindow.isAlwaysOnTop(),
          focused: electronWindow.isFocused(),
          minimized: electronWindow.isMinimized(),
          visible: electronWindow.isVisible(),
          visibleOnAllWorkspaces: electronWindow.isVisibleOnAllWorkspaces(),
        } : null,
      });
    } catch {
      // Diagnostics must never affect window behavior.
    }
  }

  private closeDuplicateElectronWindows(selected: ElectronWindowLike): void {
    try {
      const remote = require("@electron/remote") as {
        BrowserWindow: { getAllWindows(): ElectronWindowLike[] };
      };
      for (const candidate of remote.BrowserWindow.getAllWindows()) {
        if (candidate.id === selected.id || candidate.isDestroyed()) continue;
        if (this.isDedicatedElectronWindow(candidate)) candidate.close();
      }
    } catch (error) {
      console.warn("[daily-note-window-v2] Could not close duplicate native window", error);
    }
  }

  private electronWindowFor(win: Window): ElectronWindowLike | null {
    try {
      const remote = require("@electron/remote") as {
        BrowserWindow: {
          fromId(id: number): ElectronWindowLike | null;
          getAllWindows(): ElectronWindowLike[];
        };
      };
      const candidates = remote.BrowserWindow.getAllWindows().filter((candidate) => !candidate.isDestroyed());
      let directId: number | null = null;
      try {
        const evaluated = (win as Window & { eval(source: string): unknown })
          .eval("require('@electron/remote').getCurrentWindow().id");
        if (typeof evaluated === "number") directId = evaluated;
      } catch (error) {
        console.warn("[daily-note-window-v2] Direct Electron window lookup unavailable", error);
      }
      const direct = directId === null ? null : remote.BrowserWindow.fromId(directId);
      const expected = {
        x: Math.round(win.screenX),
        y: Math.round(win.screenY),
        width: Math.round(win.outerWidth),
        height: Math.round(win.outerHeight),
      };
      const ranked = candidates
        .map((candidate) => {
          const bounds = candidate.getBounds();
          const title = candidate.getTitle();
          const sizeDistance = Math.abs(bounds.width - expected.width)
            + Math.abs(bounds.height - expected.height);
          const positionDistance = Math.abs(bounds.x - expected.x)
            + Math.abs(bounds.y - expected.y);
          const titleDistance = title.startsWith("Daily Note ·") ? 0 : 1;
          return { candidate, bounds, sizeDistance, positionDistance, titleDistance };
        })
        .filter((entry) => entry.sizeDistance <= 24)
        .sort((left, right) => {
          if (left.titleDistance !== right.titleDistance) return left.titleDistance - right.titleDistance;
          if (left.sizeDistance !== right.sizeDistance) return left.sizeDistance - right.sizeDistance;
          if (left.positionDistance !== right.positionDistance) {
            return left.positionDistance - right.positionDistance;
          }
          if (left.candidate.isVisible() !== right.candidate.isVisible()) {
            return left.candidate.isVisible() ? -1 : 1;
          }
          return 0;
        });
      const selected = direct && !direct.isDestroyed() ? direct : (ranked[0]?.candidate ?? null);
      writeDiagnostic("plugin-diagnostics.json", {
        expected,
        directId,
        selected: selected ? {
          id: selected.id,
          bounds: selected.getBounds(),
          focused: selected.isFocused(),
          visible: selected.isVisible(),
          visibleOnAllWorkspaces: selected.isVisibleOnAllWorkspaces(),
        } : null,
        candidates: candidates.map((candidate) => ({
          id: candidate.id,
          bounds: candidate.getBounds(),
          alwaysOnTop: candidate.isAlwaysOnTop(),
          focused: candidate.isFocused(),
          visible: candidate.isVisible(),
          visibleOnAllWorkspaces: candidate.isVisibleOnAllWorkspaces(),
        })),
      });
      return selected;
    } catch (error) {
      console.warn("[daily-note-window-v2] Electron window bridge unavailable", error);
      writeDiagnostic("plugin-diagnostics.json", { error: String(error) });
      return null;
    }
  }

  private isDedicatedElectronWindow(candidate: ElectronWindowLike): boolean {
    return candidate.id === this.isolatedWindowID
      || candidate.getTitle().startsWith("Daily Note ·");
  }

  private cleanupPopoutDocument(): void {
    if (!this.popoutLeaf) return;
    const doc = this.popoutLeaf.view.containerEl.win.document;
    doc.body.classList.remove(BODY_CLASS);
    doc.querySelector(`.${TOOLBAR_CLASS}`)?.remove();
  }
}
