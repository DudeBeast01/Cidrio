// Finding Sid's chat again after you've pointed at it once. Cider has no
// official way to reach Sid, so this works the window the way a person would.

const STATE_CLASS = /(^is-|^has-|--|active|focus|hover|open|closed|enter|leave|selected|disabled|^v-|\d{3,})/i;

/** The selector for one step: unique inside its parent document or shadow root. */
function selectorIn(root, element) {
  const tag = element.localName;
  const unique = (s) => {
    const found = root.querySelectorAll(s);
    return found.length === 1 && found[0] === element;
  };
  if (element.id && unique(`#${CSS.escape(element.id)}`)) return `#${CSS.escape(element.id)}`;
  for (const name of ["data-testid", "aria-label", "name", "placeholder"]) {
    const value = element.getAttribute(name);
    if (value && unique(`${tag}[${name}="${CSS.escape(value)}"]`)) return `${tag}[${name}="${CSS.escape(value)}"]`;
  }
  const classes = [...element.classList].filter((c) => !STATE_CLASS.test(c)).map((c) => `.${CSS.escape(c)}`);
  if (classes.length && unique(tag + classes.join(""))) return tag + classes.join("");

  const parts = [];
  for (let node = element; node && node.nodeType === 1; node = node.parentElement) {
    let index = 1;
    for (let s = node.previousElementSibling; s; s = s.previousElementSibling) {
      if (s.localName === node.localName) index++;
    }
    parts.unshift(`${node.localName}:nth-of-type(${index})`);
    if (unique(parts.join(" > "))) break;
  }
  return parts.join(" > ");
}

/** A list of selectors, one per shadow root on the way down. */
export function pathTo(element) {
  const path = [];
  for (let node = element; node; ) {
    const root = node.getRootNode();
    path.unshift(selectorIn(root, node));
    node = root instanceof ShadowRoot ? root.host : null;
  }
  return path;
}

export function find(path) {
  if (!path?.length) return null;
  let root = document;
  let element = null;
  for (const selector of path) {
    element = root?.querySelector(selector);
    if (!element) return null;
    root = element.shadowRoot;
  }
  return element.getClientRects().length ? element : null;
}

/** Puts text in the box the way typing would, so the app notices. */
export function type(box, text) {
  box.focus();
  if (box instanceof HTMLTextAreaElement || box instanceof HTMLInputElement) {
    const proto = Object.getPrototypeOf(box);
    Object.getOwnPropertyDescriptor(proto, "value").set.call(box, text);
    box.dispatchEvent(new InputEvent("input", { bubbles: true, composed: true, data: text }));
  } else {
    const range = document.createRange();
    range.selectNodeContents(box);
    const selection = getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
    document.execCommand("insertText", false, text);
  }
}

export const contentsOf = (box) => (box.value ?? box.textContent ?? "").trim();

export function pressEnter(box) {
  const options = { key: "Enter", code: "Enter", keyCode: 13, which: 13, bubbles: true, cancelable: true, composed: true };
  box.dispatchEvent(new KeyboardEvent("keydown", options));
  box.dispatchEvent(new KeyboardEvent("keyup", options));
}

/** The conversation as a list of text blocks, newest last. */
export function blocks(area) {
  let node = area;
  // Step through wrappers that hold everything in one child.
  while (node.children.length === 1 && node.firstElementChild.children.length) node = node.firstElementChild;
  const parts = node.children.length ? [...node.children] : [node];
  return parts
    .map((part) => (part.innerText ?? "").trim().slice(0, 4000))
    .filter(Boolean)
    .slice(-100);
}

/** Tags and class names only, never text, for working out what went wrong. */
export function outline(element, depth = 0, lines = []) {
  if (!element || depth > 5 || lines.length > 150) return lines;
  const classes = [...element.classList].slice(0, 6).join(".");
  lines.push(`${"  ".repeat(depth)}${element.localName}${classes ? "." + classes : ""}`);
  for (const child of [...(element.shadowRoot?.children ?? []), ...element.children].slice(0, 12)) {
    outline(child, depth + 1, lines);
  }
  return lines;
}
