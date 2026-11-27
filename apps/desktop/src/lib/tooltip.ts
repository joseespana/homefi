// One tooltip for the whole app, drawn by HomeFi instead of the system: the system's tooltip never shows
// over the window's title-bar strip (where the top bar's buttons sit), and it's slow and unstyled elsewhere.
// Any element with a `title` gets it: the title moves to `data-tip` (so the system's doesn't show too) and is
// shown under the element after a short pause, or above it near the bottom of the window.

const DELAY_MS = 450;
const GAP = 8;
const EDGE = 8;

export function installTooltips(doc: Document = document): () => void {
  const tip = doc.createElement("div");
  tip.className = "app-tip";
  tip.setAttribute("role", "tooltip");
  tip.hidden = true;
  doc.body.appendChild(tip);

  let anchor: HTMLElement | null = null;
  let timer: ReturnType<typeof setTimeout> | undefined;

  const textOf = (el: HTMLElement) => {
    // a title set (or changed) since the last time wins over the stored one
    const title = el.getAttribute("title");
    if (title) {
      el.dataset.tip = title;
      el.removeAttribute("title");
    }
    return el.dataset.tip ?? "";
  };

  const hide = () => {
    clearTimeout(timer);
    anchor = null;
    tip.hidden = true;
  };

  const place = (el: HTMLElement) => {
    const r = el.getBoundingClientRect();
    tip.hidden = false;
    const t = tip.getBoundingClientRect();
    const below = r.bottom + GAP + t.height <= window.innerHeight - EDGE;
    const top = below ? r.bottom + GAP : r.top - GAP - t.height;
    const left = Math.min(Math.max(EDGE, r.left + r.width / 2 - t.width / 2), window.innerWidth - EDGE - t.width);
    tip.style.top = `${Math.max(EDGE, top)}px`;
    tip.style.left = `${left}px`;
  };

  const show = (el: HTMLElement, now: boolean) => {
    const text = textOf(el);
    if (!text || el === anchor) return;
    hide();
    anchor = el;
    timer = setTimeout(
      () => {
        if (anchor !== el || !el.isConnected) return;
        tip.textContent = text;
        place(el);
      },
      now ? 0 : DELAY_MS,
    );
  };

  const target = (e: Event) => (e.target instanceof Element ? (e.target.closest("[title], [data-tip]") as HTMLElement | null) : null);

  const over = (e: PointerEvent) => {
    const el = target(e);
    if (el) show(el, false);
    else if (anchor) hide();
  };
  const focus = (e: FocusEvent) => {
    const el = target(e);
    // keyboard focus only: a click also focuses, and the tip would cover what opens
    if (el && el.matches(":focus-visible")) show(el, true);
  };

  doc.addEventListener("pointerover", over, true);
  doc.addEventListener("focusin", focus, true);
  doc.addEventListener("pointerdown", hide, true);
  doc.addEventListener("focusout", hide, true);
  doc.addEventListener("keydown", hide, true);
  doc.addEventListener("scroll", hide, true);
  window.addEventListener("blur", hide);
  return () => {
    hide();
    tip.remove();
    doc.removeEventListener("pointerover", over, true);
    doc.removeEventListener("focusin", focus, true);
    doc.removeEventListener("pointerdown", hide, true);
    doc.removeEventListener("focusout", hide, true);
    doc.removeEventListener("keydown", hide, true);
    doc.removeEventListener("scroll", hide, true);
    window.removeEventListener("blur", hide);
  };
}
