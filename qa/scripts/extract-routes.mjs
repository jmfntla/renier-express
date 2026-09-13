import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

// Derived from this file's own location, never hardcoded: the script lives at
// qa/scripts/, so the repository root is two levels up. An absolute path baked
// in here works on exactly one machine and fails silently everywhere else -
// `find` on a missing directory returns nothing, the file list comes back
// empty, and the extractor reports zero routes rather than an error.
const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..') + '/';

const listed = execFileSync(
  'find',
  [`${ROOT}backend/src`, '-name', '*.controller.ts'],
  { encoding: 'utf8' },
).trim();

const files = listed ? listed.split('\n').sort() : [];
if (files.length === 0) {
  console.error(`No controllers found under ${ROOT}backend/src - is the path right?`);
  process.exit(2);
}

const HTTP = /@(Get|Post|Patch|Put|Delete)\(\s*(?:'([^']*)'|"([^"]*)")?/;
const ROLES = /@Roles\(([^)]*)\)/;
const CONTROLLER = /@Controller\(\s*(?:'([^']*)'|"([^"]*)")?/;
const GUARDS = /@UseGuards\(([^)]*)\)/;
const METHOD_SIG = /^  (?:async\s+)?([A-Za-z_][\w]*)\s*\(/;
const CLASS = /^export class (\w+)/;

const out = [];
for (const file of files) {
  const src = readFileSync(file, 'utf8');
  const lines = src.split('\n');

  // Every controller class in the file, with the decorator block above it.
  const classLines = [];
  lines.forEach((l, i) => { if (CLASS.test(l)) classLines.push(i); });

  for (let c = 0; c < classLines.length; c++) {
    const start = classLines[c];
    const end = c + 1 < classLines.length ? classLines[c + 1] : lines.length;
    const prevEnd = c === 0 ? 0 : classLines[c - 1];
    const header = lines.slice(prevEnd, start).join('\n');

    const cm = header.match(CONTROLLER);
    if (!cm) continue; // not a controller class
    const base = (cm[1] ?? cm[2] ?? '').replace(/^\/|\/$/g, '');
    const className = lines[start].match(CLASS)[1];
    const classRoles = header.match(ROLES)?.[1] ?? null;
    const classGuards = header.match(GUARDS)?.[1] ?? '';

    let buf = [];
    for (let i = start + 1; i < end; i++) {
      const line = lines[i];
      const sig = line.match(METHOD_SIG);
      if (sig && buf.length) {
        const chunk = buf.join('\n');
        const http = chunk.match(HTTP);
        if (http) {
          const path = http[2] ?? http[3] ?? '';
          const full = ('/' + [base, path].filter(Boolean).join('/')).replace(/\/+/g, '/');
          const rolesRaw = chunk.match(ROLES)?.[1] ?? classRoles;
          const guardsRaw = chunk.match(GUARDS)?.[1] ?? classGuards;
          out.push({
            file: file.replace(ROOT, ''),
            line: i + 1,
            controller: className,
            handler: sig[1],
            method: http[1].toUpperCase(),
            path: full,
            roles: rolesRaw
              ? rolesRaw.split(',').map((s) => s.trim().replace(/['"]/g, '')).filter(Boolean).sort()
              : null,
            guards: guardsRaw.split(',').map((s) => s.trim()).filter(Boolean),
          });
        }
        buf = [];
        continue;
      }
      if (sig) { buf = []; continue; }
      buf.push(line);
    }
  }
}
out.sort((a, b) => a.path.localeCompare(b.path) || a.method.localeCompare(b.method));
console.log(JSON.stringify(out, null, 1));
console.error(`extracted ${out.length} routes from ${new Set(out.map(o=>o.controller)).size} controllers`);
