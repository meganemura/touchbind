// Writes the site's two pages from the READMEs: README.md to src/content/docs/index.md and
// README.ja.md to src/content/docs/ja/index.md, both ignored by git. The site has no text
// of its own. It refuses to write when a README links a path that git does not track.

import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join, posix, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const siteDir = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const repoDir = resolve(siteDir, "..");
const contentDir = join(siteDir, "src/content/docs");
const github = "https://github.com/meganemura/touchbind";

const pages = [
  { source: "README.md", out: "index.md", japanese: false },
  { source: "README.ja.md", out: "ja/index.md", japanese: true },
];

// Starlight's language picker does the work of this line.
const languageLine = "日本語: [README.ja.md](README.ja.md)";
// The site shows the icon as its logo, and an HTML img path would not resolve under the site base.
const iconLines = ['<img src="docs/icon.png" alt="" width="128">', ""];

const japaneseChars = "\\p{Script=Han}\\p{Script=Hiragana}\\p{Script=Katakana}ー。、，．！？：；）」』】〕";
const endsJapanese = new RegExp(`[${japaneseChars}]$`, "u");
const opensBlock = /^\s*(?:[-*+]\s|\d+[.)]\s|#|\||<|>|`{3,}|~{3,}|$)/;

function refuse(where: string, because: string, todo: string): never {
  console.error(`sync: ${where}\n  because: ${because}\n  do: ${todo}`);
  process.exit(1);
}

// A file on disk can be untracked (build/, .build/), and a link to it would open nothing on GitHub.
const tracked = execFileSync("git", ["ls-files", "-z"], { cwd: repoDir, encoding: "utf8" }).split("\0").filter(Boolean);

const rendered = pages.map((page) => ({ page, text: render(page.source, page.japanese) }));
rmSync(contentDir, { recursive: true, force: true });
for (const { page, text } of rendered) {
  const file = join(contentDir, page.out);
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, text);
}
console.log(`sync: ${rendered.length} pages`);

function render(source: string, japanese: boolean): string {
  let lines = readFileSync(join(repoDir, source), "utf8").split("\n");
  if (iconLines.every((line, i) => lines[i] === line)) lines = lines.slice(iconLines.length);
  const title = /^# (.+)$/.exec(lines[0])?.[1].trim();
  if (title === undefined) refuse(source, "its first line is not a `# ` heading", "start the README with `# TouchBind`; the page takes its title from it");
  lines = lines.slice(1).filter((line) => line !== languageLine);
  lines = rewriteLinks(lines, (target) => rewriteTarget(target, source));
  if (japanese) lines = joinJapaneseLines(lines);
  const frontmatter = [
    "---",
    `title: ${JSON.stringify(title)}`,
    // Starlight adds the site title to the page title, and both are the product name.
    `head: [{ tag: "title", content: ${JSON.stringify(title)} }]`,
    `editUrl: ${JSON.stringify(`${github}/edit/main/${source}`)}`,
    "---",
    "",
    `<!-- Written by site/scripts/sync.ts from ${source}. Edit that file. -->`,
    "",
  ];
  return `${[...frontmatter, lines.join("\n").trim()].join("\n")}\n`;
}

/** A link relative to the repository opens the file on GitHub; a full URL or a `#` anchor stays. */
function rewriteTarget(target: string, from: string): string {
  if (/^[a-z][a-z0-9+.-]*:/i.test(target) || target.startsWith("#")) return target;
  const [pathPart, hash] = target.split("#", 2) as [string, string | undefined];
  const path = posix.normalize(posix.join(posix.dirname(from), pathPart)).replace(/\/$/, "");
  const kind = tracked.includes(path) ? "blob" : tracked.some((file) => file.startsWith(`${path}/`)) ? "tree" : undefined;
  if (kind === undefined) refuse(`${from} link ${target}`, `git does not track ${path}`, "fix the link in the README, or link a full URL");
  return `${github}/${kind}/main/${path}${hash ? `#${hash}` : ""}`;
}

/** Calls `visit` with each line and whether a fence holds it. A fence line itself counts as held. */
function eachLine(lines: string[], visit: (line: string, fenced: boolean) => void): void {
  let fence: string | undefined;
  for (const line of lines) {
    const marker = /^\s*(`{3,}|~{3,})/.exec(line)?.[1];
    if (fence === undefined && marker !== undefined) {
      fence = marker;
      visit(line, true);
    } else if (fence !== undefined) {
      visit(line, true);
      if (marker !== undefined && marker[0] === fence[0] && marker.length >= fence.length && line.trim() === marker) fence = undefined;
    } else {
      visit(line, false);
    }
  }
}

/** Replaces the target of each inline link outside fences and inline code. */
function rewriteLinks(lines: string[], rewrite: (target: string) => string): string[] {
  const out: string[] = [];
  eachLine(lines, (line, fenced) => {
    if (fenced) {
      out.push(line);
      return;
    }
    // Odd pieces are inside backticks.
    const pieces = line.split(/(`+[^`]*`+)/);
    out.push(
      pieces
        .map((piece, i) =>
          i % 2 === 1 ? piece : piece.replace(/(\]\()([^)\s]+)((?:\s+"[^"]*")?\))/g, (_, open, target, close) => open + rewrite(target) + close),
        )
        .join(""),
    );
  });
  return out;
}

/**
 * Joins a Japanese sentence to the next line of the same paragraph. README.ja.md puts one
 * sentence on each line, and Markdown turns that line break into a space, which Japanese
 * text does not have between sentences. A line is joined only when it ends in a Japanese
 * character and the next line continues the paragraph: not blank, and not a list item,
 * heading, table row, quote, HTML or fence.
 */
function joinJapaneseLines(lines: string[]): string[] {
  const out: string[] = [];
  let previousFenced = true;
  eachLine(lines, (line, fenced) => {
    const prev = out.at(-1);
    const continues =
      !fenced &&
      !previousFenced &&
      prev !== undefined &&
      endsJapanese.test(prev) &&
      // A hard break ends the line on purpose.
      !/ {2}$|\\$/.test(prev) &&
      // CommonMark does not close `**` after "。" when a letter follows it.
      !/[*_]$/.test(prev) &&
      !/^\s*(?:#|\||>)/.test(prev) &&
      !opensBlock.test(line);
    if (continues) out[out.length - 1] = prev + line.trimStart();
    else out.push(line);
    previousFenced = fenced;
  });
  return out;
}
