// Deterministic LOCAL-REVIEW candidate. No database/network/filesystem writes.
import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
const root = new URL('../../../', import.meta.url);
export const sha256 = text => createHash('sha256').update(text).digest('hex');
export const inputs = [
  'supabase/drafts/main-rollout-review/preconditions.sql',
  'supabase/migrations/20261107120000_shared_incubation_access.sql',
  'supabase/drafts/shared-access-review/containment.sql',
  'supabase/drafts/shared-access-review/batch_access.sql',
  'supabase/drafts/shared-access-review/workspace_read.sql',
  'supabase/drafts/shared-access-review/access_history_read.sql',
  'supabase/drafts/main-rollout-review/finalize.sql',
];
export function source(path) {
  return readFileSync(new URL(path, root), 'utf8').replaceAll('\r\n', '\n');
}
export function assemble() {
  const chunks = inputs.map((path, index) => {
    let sql = source(path);
    if (index === 1) {
      // Exact additive base only: no historical RPC, RLS, grants, rollback,
      // remote_schema, extensions, publication or default-privilege changes.
      const start = sql.indexOf('alter table public.incubator_sessions\n');
      const end = sql.indexOf('-- 6. CLIENT-FACING RPCs');
      if (start < 0 || end < start) throw new Error('Historical extraction anchors changed');
      sql = sql.slice(start, end);
      // Remove the incomplete section-6 comment delimiter left by extraction.
      sql = sql.slice(0, sql.lastIndexOf('-- ----------------------------------------------------------------------------'));
    }
    // Keep every draft's local opt-in check, but commit nothing between phases.
    sql = sql.replace(/^(?:begin|commit);\s*$/gmi, '');
    return `-- SOURCE ${path}\n${sql.trim()}\n`;
  });
  return '-- NOT AUTHORIZED FOR HOSTED USE. Disposable local review only.\n' +
    'begin;\nset local lock_timeout = \'5s\';\nset local statement_timeout = \'60s\';\n' +
    chunks.join('\n') + '\ncommit;\n';
}
export function manifest() {
  const sql = assemble();
  return {
    status: 'LOCAL_REVIEW_ONLY_NOT_HOSTED_APPROVAL',
    hash_encoding: 'UTF-8 with CRLF normalized to LF',
    base: 'feb6b7a26e33d9c5cb01aff376a529ab8496e140',
    candidate: { bytes: Buffer.byteLength(sql), sha256: sha256(sql) },
    inputs: inputs.map((path, index) => ({
      order: index + 1, path, sha256: sha256(source(path)),
      selection: index === 1 ? 'additive base: owner column through internal write helpers; omit client RPCs/RLS/grants' : 'whole file; remove standalone transaction boundaries',
    })),
  };
}
if (process.argv[1] && import.meta.url === new URL(`file:///${process.argv[1].replaceAll('\\', '/')}`).href) {
  if (process.argv.length !== 3 || !['--print', '--manifest'].includes(process.argv[2])) {
    throw new Error('Use --print or --manifest; no apply/deploy mode exists');
  }
  process.stdout.write(process.argv[2] === '--print' ? assemble() : JSON.stringify(manifest(), null, 2) + '\n');
}
