#!/usr/bin/env node

import { spawnSync } from 'node:child_process';
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  readFileSync,
  renameSync,
  rmSync,
  writeFileSync,
} from 'node:fs';
import { basename, dirname, extname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const FLOW_PACKAGE = '@local/harness-flow';
const MAP_PACKAGE = '@local/harness-map';
const MANAGED_START = '# >>> dsh-installer managed settings >>>';
const MANAGED_END = '# <<< dsh-installer managed settings <<<';
const RECOVERY_DIR = '.dsh-installer-recovery';
const TRANSACTION_FILES = ['package.json', 'cordis.patch.yml', 'pnpm-lock.yaml', 'pnpm-workspace.yaml'];

function unique(values) {
  return [...new Set(values)];
}

export function mergeManifest(template, current, flowSpec, mapSpec) {
  const templateProfile = template.dsh?.profile ?? {};
  const currentProfile = current.dsh?.profile ?? {};
  return {
    ...template,
    ...current,
    dependencies: {
      ...template.dependencies,
      ...current.dependencies,
      [FLOW_PACKAGE]: flowSpec,
      [MAP_PACKAGE]: mapSpec,
    },
    dsh: {
      ...template.dsh,
      ...current.dsh,
      profile: {
        ...templateProfile,
        ...currentProfile,
        bundles: unique([
          ...(templateProfile.bundles ?? []),
          ...(currentProfile.bundles ?? []),
          FLOW_PACKAGE,
          MAP_PACKAGE,
        ]),
      },
    },
  };
}

function yamlSingleQuoted(value) {
  return `'${value.replaceAll("'", "''")}'`;
}

function withoutManagedBlock(content) {
  const start = content.indexOf(MANAGED_START);
  const end = content.indexOf(MANAGED_END);
  if ((start === -1) !== (end === -1)) {
    throw new Error('Profile patch has an incomplete dsh-installer managed block');
  }
  if (start === -1) return content.trimEnd();
  if (end < start || content.indexOf(MANAGED_START, start + MANAGED_START.length) !== -1) {
    throw new Error('Profile patch has invalid duplicate dsh-installer managed blocks');
  }
  const after = end + MANAGED_END.length;
  return `${content.slice(0, start).trimEnd()}\n${content.slice(after).trimStart()}`.trimEnd();
}

export function mergePatch(templateContent, currentContent, documentsDirectory) {
  const base = withoutManagedBlock(currentContent ?? templateContent);
  const managed = `${MANAGED_START}
- id: ui-settings-general
  name: "@deepseek-ai/dsh-client-ui-settings-general"
  config:
    welcomeNoticeVersion: 2026-09-28.1
- id: agent-preset-registry
  name: "@deepseek-ai/dsh-agent-preset-registry"
  config:
    default: harness-flow
    selectedDefault: harness-flow
- id: workspace-controller
  name: "@deepseek-ai/dsh-api-workspace-controller"
  config:
    documentsDirectory: ${yamlSingleQuoted(documentsDirectory)}
${MANAGED_END}`;
  return `${base === '' ? '' : `${base}\n`}\n${managed}\n`.replace(/^\n/, '');
}

function parseArguments(argv) {
  const options = {};
  for (let index = 0; index < argv.length; index += 2) {
    const key = argv[index];
    const value = argv[index + 1];
    if (!key?.startsWith('--') || value === undefined) throw new Error(`Invalid argument near ${key ?? '<end>'}`);
    options[key.slice(2)] = value;
  }
  for (const key of ['profile', 'template-package', 'template-patch', 'documents-directory', 'flow-spec', 'map-spec']) {
    if (options[key] === undefined) throw new Error(`Missing --${key}`);
  }
  return options;
}

function assertProfilePath(profile) {
  if (basename(profile).toLowerCase() !== 'web' || basename(dirname(profile)).toLowerCase() !== 'profiles') {
    throw new Error(`Refusing unexpected profile path: ${profile}`);
  }
}

function atomicWrite(filename, content) {
  const temporary = `${filename}.dsh-installer-${process.pid}.tmp`;
  writeFileSync(temporary, content, 'utf8');
  renameSync(temporary, filename);
}

function readJson(filename) {
  return JSON.parse(readFileSync(filename, 'utf8'));
}

function runPnpm(pnpmCommand, args, options = {}) {
  let command = pnpmCommand;
  let commandArguments = args;
  if (process.platform === 'win32' && extname(pnpmCommand).toLowerCase() === '.cmd') {
    const entry = join(dirname(resolve(pnpmCommand)), 'node_modules', 'pnpm', 'bin', 'pnpm.cjs');
    if (!existsSync(entry)) throw new Error(`Cannot find pnpm entry point beside ${pnpmCommand}`);
    command = process.execPath;
    commandArguments = [entry, ...args];
  }
  const result = spawnSync(command, commandArguments, {
    cwd: options.cwd,
    env: process.env,
    encoding: options.capture ? 'utf8' : undefined,
    stdio: options.capture ? ['ignore', 'pipe', 'pipe'] : 'inherit',
    shell: false,
    windowsHide: true,
  });
  if (result.error !== undefined) throw result.error;
  if (result.status !== 0) {
    const detail = options.capture ? `${result.stderr ?? ''}${result.stdout ?? ''}`.trim() : '';
    throw new Error(`pnpm ${args.join(' ')} exited with ${result.status}${detail === '' ? '' : `: ${detail}`}`);
  }
  return options.capture ? String(result.stdout).trim() : '';
}

function recoveryPath(profile) {
  const path = join(profile, RECOVERY_DIR);
  if (dirname(path) !== profile || basename(path) !== RECOVERY_DIR) throw new Error(`Unsafe recovery path: ${path}`);
  return path;
}

function writeRecoveryState(recovery, state) {
  atomicWrite(join(recovery, 'state.json'), `${JSON.stringify(state, null, 2)}\n`);
}

function restoreRecovery(profile, recovery, state) {
  const modules = join(profile, 'node_modules');
  const savedModules = join(recovery, 'node_modules');
  if (existsSync(savedModules)) {
    if (existsSync(modules)) rmSync(modules, { recursive: true, force: true });
    renameSync(savedModules, modules);
  } else if (!state.nodeModules && state.phase !== 'backing-up' && existsSync(modules)) {
    rmSync(modules, { recursive: true, force: true });
  }
  for (const filename of TRANSACTION_FILES) {
    const target = join(profile, filename);
    if (existsSync(target)) rmSync(target, { force: true });
    if (state.files[filename]) copyFileSync(join(recovery, filename), target);
  }
  rmSync(recovery, { recursive: true, force: true });
}

function recoverInterrupted(profile, recovery) {
  if (!existsSync(recovery)) return;
  const stateFile = join(recovery, 'state.json');
  if (!existsSync(stateFile)) {
    rmSync(recovery, { recursive: true, force: true });
    return;
  }
  const state = readJson(stateFile);
  if (resolve(state.profile) !== profile) throw new Error(`Recovery directory belongs to another profile: ${state.profile}`);
  if (state.phase === 'complete') {
    rmSync(recovery, { recursive: true, force: true });
    return;
  }
  restoreRecovery(profile, recovery, state);
}

function startRecovery(profile, recovery) {
  mkdirSync(recovery);
  const modules = join(profile, 'node_modules');
  const state = { version: 1, profile, phase: 'backing-up', nodeModules: existsSync(modules), files: {} };
  for (const filename of TRANSACTION_FILES) {
    const source = join(profile, filename);
    const present = existsSync(source);
    state.files[filename] = present;
    if (present) copyFileSync(source, join(recovery, filename));
  }
  writeRecoveryState(recovery, state);
  if (state.nodeModules) {
    renameSync(modules, join(recovery, 'node_modules'));
  }
  state.phase = 'prepared';
  writeRecoveryState(recovery, state);
  return state;
}

function durableBackup(profile, filename) {
  const source = join(profile, filename);
  const backup = join(profile, `${filename}.pre-dsh-installer.bak`);
  if (existsSync(source) && !existsSync(backup)) copyFileSync(source, backup);
}

function samePath(left, right) {
  const normalize = value => resolve(value).replaceAll('\\', '/').toLowerCase();
  return normalize(left) === normalize(right);
}

export function installProfile(rawOptions) {
  const profile = resolve(rawOptions.profile);
  assertProfilePath(profile);
  mkdirSync(profile, { recursive: true });
  const recovery = recoveryPath(profile);
  recoverInterrupted(profile, recovery);
  const state = startRecovery(profile, recovery);
  try {
    durableBackup(profile, 'package.json');
    durableBackup(profile, 'cordis.patch.yml');
    const templateManifest = readJson(resolve(rawOptions['template-package']));
    const manifestFile = join(profile, 'package.json');
    const currentManifest = state.files['package.json'] ? readJson(join(recovery, 'package.json')) : {};
    const manifest = mergeManifest(templateManifest, currentManifest, rawOptions['flow-spec'], rawOptions['map-spec']);
    atomicWrite(manifestFile, `${JSON.stringify(manifest, null, 2)}\n`);

    const templatePatch = readFileSync(resolve(rawOptions['template-patch']), 'utf8');
    const currentPatch = state.files['cordis.patch.yml'] ? readFileSync(join(recovery, 'cordis.patch.yml'), 'utf8') : undefined;
    atomicWrite(join(profile, 'cordis.patch.yml'), mergePatch(templatePatch, currentPatch, rawOptions['documents-directory']));

    const pnpmCommand = rawOptions.pnpm ?? (process.platform === 'win32' ? 'pnpm.cmd' : 'pnpm');
    runPnpm(pnpmCommand, ['--dir', profile, 'install', '--force', '--no-frozen-lockfile']);
    const pnpmVersion = runPnpm(pnpmCommand, ['--version'], { capture: true });
    const expectedStore = runPnpm(pnpmCommand, ['--dir', profile, 'store', 'path'], { capture: true });
    const modulesMetadata = readJson(join(profile, 'node_modules', '.modules.yaml'));
    if (modulesMetadata.packageManager !== `pnpm@${pnpmVersion}`) {
      throw new Error(`Profile was linked by ${modulesMetadata.packageManager}, expected pnpm@${pnpmVersion}`);
    }
    if (!samePath(modulesMetadata.storeDir, expectedStore)) {
      throw new Error(`Profile store is ${modulesMetadata.storeDir}, expected ${expectedStore}`);
    }
    for (const packageName of [FLOW_PACKAGE, MAP_PACKAGE]) {
      if (!existsSync(join(profile, 'node_modules', ...packageName.split('/'), 'package.json'))) {
        throw new Error(`Installed profile cannot resolve ${packageName}`);
      }
    }

    state.phase = 'complete';
    writeRecoveryState(recovery, state);
    rmSync(recovery, { recursive: true, force: true });
    process.stdout.write(`Profile dependencies linked with pnpm ${pnpmVersion} at ${expectedStore}\n`);
  } catch (error) {
    try {
      restoreRecovery(profile, recovery, state);
    } catch (restoreError) {
      throw new AggregateError([error, restoreError], `Profile install failed and recovery also failed at ${recovery}`);
    }
    throw error;
  }
}

const isMain = process.argv[1] !== undefined && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  try {
    installProfile(parseArguments(process.argv.slice(2)));
  } catch (error) {
    process.stderr.write(`Profile install failed: ${error instanceof Error ? error.message : String(error)}\n`);
    process.exitCode = 1;
  }
}
