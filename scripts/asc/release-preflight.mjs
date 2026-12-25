// Read-only preflight for one signed-off manual App Review submission.
// Run through scripts/asc/asc.mjs with RELEASE_VERSION, RELEASE_BUILD and RELEASE_PHASE=before-create or before-submit.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const APP = '6756225286';
const VERSION = process.env.RELEASE_VERSION;
const BUILD = process.env.RELEASE_BUILD;
const git = (...args) => execFileSync('git', ['-C', root, ...args], {encoding:'utf8'});
const txt = name => fs.readFileSync(path.join(root, 'docs/aso/en-US', name), 'utf8').trim();
const editable = new Set(['PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'METADATA_REJECTED']);

export default async function preflight(api) {
  const phase = process.env.RELEASE_PHASE;
  assert(/^\d+(\.\d+){2}$/.test(VERSION ?? '') && /^\d+$/.test(BUILD ?? ''), 'RELEASE_VERSION and RELEASE_BUILD are required');
  assert(['inspect', 'before-create', 'before-submit'].includes(phase), 'invalid release phase');
  assert.equal(git('branch', '--show-current').trim(), 'main', 'release checkout must be main');
  assert.equal(git('rev-parse', 'HEAD').trim(), git('rev-parse', 'origin/main').trim(), 'main differs from origin/main');
  assert.equal(git('status', '--porcelain').trim(), '', 'release checkout is dirty');
  const tree = git('ls-tree', '-r', 'HEAD', '--', 'BibleAI', 'BibleAIUITests',
    'BibleAI.xcodeproj', 'BibleAI.xcworkspace', 'Podfile', 'Podfile.lock', '.github/workflows');
  const digest = createHash('sha256').update(tree).digest('hex');
  const signoff = fs.readFileSync(path.join(root, `docs/testing/build${BUILD}-qa-signoff.md`), 'utf8');
  assert(signoff.includes('Native input ' + digest), 'native source differs from the sign-off');

  const app = (await api.get('/v1/apps/' + APP)).data;
  assert.equal(app.attributes.bundleId, 'com.shawncarpenter.bibleai-companion');
  const builds = await api.get('/v1/builds?filter[app]=' + APP +
    '&filter[processingState]=VALID&sort=-uploadedDate&limit=50&include=preReleaseVersion');
  const pre = new Map((builds.included ?? []).map(v => [v.id, v.attributes]));
  const build = builds.data.find(b => {
    const v = pre.get(b.relationships?.preReleaseVersion?.data?.id);
    return b.attributes.version === BUILD && v?.version === VERSION && v?.platform === 'IOS';
  });
  assert(build && build.attributes.processingState === 'VALID' && !build.attributes.expired,
    'approved build is missing, invalid, or expired');
  assert.equal(build.attributes.usesNonExemptEncryption, false, 'encryption declaration changed');

  const versions = await api.all('/v1/apps/' + APP + '/appStoreVersions?filter[platform]=IOS');
  if (phase === 'inspect') return {phase, version: VERSION, build: BUILD, digest,
    versions: versions.map(v => ({version:v.attributes.versionString,
      state:v.attributes.appStoreState, release:v.attributes.releaseType}))};
  const live = versions.find(v => v.attributes.appStoreState === 'READY_FOR_SALE');
  const order = v => v.split('.').reduce((sum, part) => sum * 1000 + Number(part), 0);
  assert(live && order(live.attributes.versionString) < order(VERSION), 'live version is missing or not older');
  const target = versions.find(v => v.attributes.versionString === VERSION);
  const active = (await api.all('/v1/reviewSubmissions?filter[app]=' + APP + '&filter[platform]=IOS'))
    .filter(s => ['WAITING_FOR_REVIEW','IN_REVIEW','READY_FOR_REVIEW','UNRESOLVED_ISSUES'].includes(s.attributes.state));
  assert.equal(active.length, 0, 'another review submission is active');
  if (phase === 'before-create') {
    assert(!target || (editable.has(target.attributes.appStoreState) && target.attributes.releaseType === 'MANUAL'),
      'existing target is not editable with manual release');
    return {phase, version: VERSION, build: BUILD, targetState: target?.attributes.appStoreState ?? 'absent', digest};
  }
  assert(target && editable.has(target.attributes.appStoreState), 'target version is not editable');
  assert.equal(target.attributes.releaseType, 'MANUAL', 'release must be manual');
  const locales = await api.all('/v1/appStoreVersions/' + target.id + '/appStoreVersionLocalizations');
  const loc = locales.find(l => l.attributes.locale === 'en-US');
  assert(loc, 'missing en-US localization');
  for (const [key, file] of Object.entries({
    description:'description.txt', keywords:'keywords.txt', promotionalText:'promotional_text.txt',
    whatsNew:'release_notes.txt', supportUrl:'support_url.txt', marketingUrl:'marketing_url.txt'
  })) assert.equal((loc.attributes[key] ?? '').trim(), txt(file), 'metadata mismatch: ' + key);

  const liveLocs = await api.all('/v1/appStoreVersions/' + live.id + '/appStoreVersionLocalizations');
  const liveLoc = liveLocs.find(l => l.attributes.locale === 'en-US');
  assert(liveLoc, 'missing live en-US localization');
  async function assets(id, setType, collection, relation, typeKey) {
    const sets = await api.all('/v1/appStoreVersionLocalizations/' + id + '/' + setType);
    const result = {};
    for (const set of sets) {
      const items = await api.all('/v1/' + relation + '/' + set.id + '/' + collection);
      assert(items.every(i => i.attributes.assetDeliveryState?.state === 'COMPLETE'), 'asset processing incomplete');
      result[set.attributes[typeKey]] = items.map(i => i.attributes.sourceFileChecksum ?? i.attributes.fileName);
    }
    return result;
  }
  for (const [sets, collection, relation, key] of [
    ['appScreenshotSets','appScreenshots','appScreenshotSets','screenshotDisplayType'],
    ['appPreviewSets','appPreviews','appPreviewSets','previewType']
  ]) {
    const previous = await assets(liveLoc.id, sets, collection, relation, key);
    const current = await assets(loc.id, sets, collection, relation, key);
    assert.deepEqual(current, previous, 'copied ' + sets + ' differ from live');
  }
  const attached = await api.get('/v1/appStoreVersions/' + target.id + '/build').catch(e => {
    if (e.status === 404) return {data:null}; throw e;
  });
  assert(!attached.data || attached.data.id === build.id, 'another build is attached');
  return {phase, version: VERSION, build: BUILD, state: target.attributes.appStoreState,
    release: target.attributes.releaseType, digest};
}
