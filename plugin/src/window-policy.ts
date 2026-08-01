export type ShortcutWindowAction = "hide" | "summon";

export function shortcutWindowAction(hasFocusedDailyNoteWindow: boolean): ShortcutWindowAction {
  return hasFocusedDailyNoteWindow ? "hide" : "summon";
}
