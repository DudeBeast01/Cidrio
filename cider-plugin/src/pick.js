// "Click the thing": highlights what's under the pointer and returns the choice.

export function pick(message, narrow) {
  return new Promise((resolve) => {
    const banner = document.createElement("div");
    banner.style.cssText =
      "position:fixed;left:50%;top:16px;transform:translateX(-50%);z-index:2147483647;pointer-events:none;" +
      "background:#000;color:#fff;border:1px solid #fff5;border-radius:12px;padding:10px 16px;font:14px system-ui;text-align:center";
    banner.textContent = `${message}. Up arrow: bigger area. Down: smaller. Esc: cancel.`;
    const box = document.createElement("div");
    box.style.cssText =
      "position:fixed;z-index:2147483646;pointer-events:none;border:2px solid #0a84ff;background:#0a84ff22;border-radius:6px";
    document.body.append(box, banner);

    let under = null;
    let widen = 0;
    const chosen = () => {
      let element = under && narrow ? under.closest(narrow) : under;
      for (let i = 0; element && i < widen; i++) element = element.parentElement ?? element;
      return element;
    };
    const paint = () => {
      const element = chosen();
      const r = element?.getBoundingClientRect();
      Object.assign(box.style, r
        ? { display: "block", left: `${r.left}px`, top: `${r.top}px`, width: `${r.width}px`, height: `${r.height}px` }
        : { display: "none" });
    };
    const swallow = (event) => {
      event.preventDefault();
      event.stopImmediatePropagation();
    };
    const handlers = {
      pointermove(event) {
        const target = event.composedPath()[0];
        if (target !== under) widen = 0;
        under = target;
        paint();
      },
      pointerdown: swallow,
      mousedown: swallow,
      mouseup: swallow,
      pointerup: swallow,
      click(event) {
        swallow(event);
        under = event.composedPath()[0];
        const element = chosen();
        if (element) done(element);
      },
      keydown(event) {
        if (!["Escape", "ArrowUp", "ArrowDown"].includes(event.key)) return;
        swallow(event);
        if (event.key === "Escape") return done(null);
        widen = Math.max(0, widen + (event.key === "ArrowUp" ? 1 : -1));
        paint();
      },
    };
    function done(element) {
      for (const [name, handler] of Object.entries(handlers)) window.removeEventListener(name, handler, true);
      box.remove();
      banner.remove();
      resolve(element);
    }
    for (const [name, handler] of Object.entries(handlers)) window.addEventListener(name, handler, true);
  });
}
