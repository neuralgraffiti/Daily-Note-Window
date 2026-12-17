// Keep the async note-opening sequence and its cancellation policy in one place.
export class WindowPresentation<Request, File, Leaf> {
  private generation = 0;
  private pending = false;

  constructor(private readonly actions: {
    ensureNote(request: Request): Promise<File>;
    ensureLeaf(file: File, isCurrent: () => boolean): Promise<Leaf>;
    revealInactive(leaf: Leaf, request: Request): void;
    openFile(leaf: Leaf, file: File): Promise<void>;
    focusEditor(leaf: Leaf, file: File, request: Request, isCurrent: () => boolean): void;
    hide(): void;
  }) {}

  get isPending(): boolean {
    return this.pending;
  }

  async show(request: Request): Promise<void> {
    const generation = ++this.generation;
    this.pending = true;
    const isCurrent = (): boolean => generation === this.generation;
    try {
      const file = await this.actions.ensureNote(request);
      if (!isCurrent()) return;
      const leaf = await this.actions.ensureLeaf(file, isCurrent);
      if (!isCurrent()) return;
      this.actions.revealInactive(leaf, request);
      if (!isCurrent()) return;
      await this.actions.openFile(leaf, file);
      if (!isCurrent()) return;
      this.actions.focusEditor(leaf, file, request, isCurrent);
    } finally {
      if (isCurrent()) this.pending = false;
    }
  }

  hide(): void {
    ++this.generation;
    this.pending = false;
    this.actions.hide();
  }

  invalidate(): void {
    ++this.generation;
    this.pending = false;
  }
}
