import assert from 'node:assert/strict';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import test from 'node:test';
import { installProfile, mergeManifest, mergePatch } from '../install-profile.mjs';

const template = {
  name: 'dsh-profile-web',
  private: true,
  dependencies: {},
  dsh: { profile: { bundles: ['@deepseek-ai/dsh-base', '@deepseek-ai/dsh-web-app'] } },
};

test('manifest merge preserves unrelated profile dependencies and bundles', () => {
  const current = {
    ...template,
    custom: { keep: true },
    dependencies: { 'is-number': '7.0.0', '@local/harness-map': 'old-ref' },
    dsh: { profile: { bundles: ['@deepseek-ai/dsh-base', '@example/custom-bundle'] } },
  };
  const result = mergeManifest(template, current, 'flow-ref', 'map-ref');
  assert.deepEqual(result.custom, { keep: true });
  assert.equal(result.dependencies['is-number'], '7.0.0');
  assert.equal(result.dependencies['@local/harness-flow'], 'flow-ref');
  assert.equal(result.dependencies['@local/harness-map'], 'map-ref');
  assert.deepEqual(result.dsh.profile.bundles, [
    '@deepseek-ai/dsh-base',
    '@deepseek-ai/dsh-web-app',
    '@example/custom-bundle',
    '@local/harness-flow',
    '@local/harness-map',
  ]);
});

test('patch merge preserves user text and replaces one managed block idempotently', () => {
  const existing = `# keep this user comment
- id: custom-provider
  name: "@example/custom-provider"
  config:
    preference: keep-me
${'# >>> dsh-installer managed settings >>>'}
- id: old-managed-value
  disabled: true
${'# <<< dsh-installer managed settings <<<'}
`;
  const once = mergePatch('unused', existing, "C:\\dsh's files");
  const twice = mergePatch('unused', once, "C:\\dsh's files");
  assert.equal(twice, once);
  assert.match(once, /preference: keep-me/);
  assert.match(once, /default: harness-flow/);
  assert.match(once, /selectedDefault: harness-flow/);
  assert.match(once, /documentsDirectory: 'C:\\dsh''s files'/);
  assert.equal((once.match(/# >>> dsh-installer managed settings >>>/g) ?? []).length, 1);
  assert.doesNotMatch(once, /old-managed-value/);
});

test('patch merge refuses an incomplete managed block', () => {
  assert.throws(
    () => mergePatch('unused', '# >>> dsh-installer managed settings >>>\n', 'C:\\dsh'),
    /incomplete/,
  );
});

test('failed package installation restores manifest, patch, lockfile, and node_modules', () => {
  const root = mkdtempSync(join(tmpdir(), 'dsh-installer-rollback-'));
  const profile = join(root, 'profiles', 'web');
  mkdirSync(join(profile, 'node_modules'), { recursive: true });
  const originalManifest = `${JSON.stringify({ ...template, dependencies: { 'is-number': '7.0.0' } }, null, 2)}\n`;
  const originalPatch = '# preserve-this-patch\n';
  const originalLock = 'lockfileVersion: 9.0\n';
  writeFileSync(join(profile, 'package.json'), originalManifest);
  writeFileSync(join(profile, 'cordis.patch.yml'), originalPatch);
  writeFileSync(join(profile, 'pnpm-lock.yaml'), originalLock);
  writeFileSync(join(profile, 'node_modules', 'sentinel.txt'), 'old modules');
  const templatePackage = join(root, 'template-package.json');
  const templatePatch = join(root, 'template-patch.yml');
  writeFileSync(templatePackage, `${JSON.stringify(template)}\n`);
  writeFileSync(templatePatch, '- id: original\n  disabled: true\n');
  try {
    assert.throws(() => installProfile({
      profile,
      'template-package': templatePackage,
      'template-patch': templatePatch,
      'documents-directory': join(root, 'documents'),
      'flow-spec': 'flow-ref',
      'map-spec': 'map-ref',
      pnpm: join(root, 'missing-pnpm'),
    }));
    assert.equal(readFileSync(join(profile, 'package.json'), 'utf8'), originalManifest);
    assert.equal(readFileSync(join(profile, 'cordis.patch.yml'), 'utf8'), originalPatch);
    assert.equal(readFileSync(join(profile, 'pnpm-lock.yaml'), 'utf8'), originalLock);
    assert.equal(readFileSync(join(profile, 'node_modules', 'sentinel.txt'), 'utf8'), 'old modules');
    assert.equal(existsSync(join(profile, '.dsh-installer-recovery')), false);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
