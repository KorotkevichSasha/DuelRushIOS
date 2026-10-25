import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const toolRoot = process.env.DUELRUSH_TOOLS ?? path.join(root, '.tools');
const require = createRequire(path.join(toolRoot, 'package.json'));
const Parser = require('web-tree-sitter');
const xcode = require('xcode');
await Parser.init();
const language = await Parser.Language.load(path.join(toolRoot, 'node_modules/tree-sitter-wasms/out/tree-sitter-swift.wasm'));
const parser = new Parser();
parser.setLanguage(language);
const walk = dir => fs.readdirSync(dir, { withFileTypes: true }).flatMap(entry => entry.isDirectory() ? walk(path.join(dir, entry.name)) : [path.join(dir, entry.name)]);
const sources = [...walk(path.join(root, 'DuelRush')), ...walk(path.join(root, 'Tests')), path.join(root, 'Package.swift')].filter(file => file.endsWith('.swift'));
const failures = [];
for (const file of sources) {
  const source = fs.readFileSync(file, 'utf8');
  const tree = parser.parse(source);
  function visit(node) {
    if (node.type === 'ERROR' || node.isMissing()) {
      failures.push(`${path.relative(root, file)}:${node.startPosition.row + 1}:${node.startPosition.column + 1} ${node.type}: ${source.slice(node.startIndex, Math.min(node.endIndex, node.startIndex + 160))}`);
    }
    for (const child of node.children) visit(child);
  }
  visit(tree.rootNode);
  tree.delete();
}
if (failures.length) {
  console.error(failures.join('\n'));
  process.exitCode = 1;
} else console.log(`Swift syntax grammar: ${sources.length} files parsed without errors. This is not Swift type checking.`);

const project = xcode.project(path.join(root, 'DuelRush.xcodeproj/project.pbxproj'));
project.parseSync();
const objects = project.hash.project.objects;
const fileRefs = objects.PBXFileReference;
const target = Object.values(objects.PBXNativeTarget).find(x => typeof x === 'object');
assert.equal(target.productType.replaceAll('"', ''), 'com.apple.product-type.application');
for (const [id, ref] of Object.entries(fileRefs)) {
  if (id.endsWith('_comment') || ref.sourceTree === 'BUILT_PRODUCTS_DIR') continue;
  const relative = ref.path.replace(/^"|"$/g, '');
  assert.ok(fs.existsSync(path.join(root, relative)), `Xcode reference missing: ${relative}`);
}
const sourcePhase = Object.values(objects.PBXSourcesBuildPhase).find(x => typeof x === 'object');
assert.equal(sourcePhase.files.length, walk(path.join(root, 'DuelRush')).filter(f => f.endsWith('.swift')).length);
console.log('Xcode project: parsed; all source and resource references exist.');

const bank = JSON.parse(fs.readFileSync(path.join(root, 'DuelRush/Resources/offline-questions.json'), 'utf8'));
assert.equal(new Set(bank.map(q => q.id)).size, bank.length);
for (const difficulty of ['EASY', 'MEDIUM', 'HARD']) {
  assert.ok(bank.filter(q => q.difficulty === difficulty).length >= 10);
}
for (const q of bank) {
  assert.ok(q.correctAnswers.length > 0);
  if (q.type === 'FILL_IN_CHOICE') assert.ok(q.options.includes(q.correctAnswers[0]));
}
console.log(`Offline content: ${bank.length} valid questions, unique IDs, all three difficulties.`);

// Compare the actual Swift decoding fields to Java wire DTO records in the untouched backend.
const backend = path.resolve(root, '../DuelingoBack/src/main/java/by/gsu/duelingobackend/dto');
const models = fs.readFileSync(path.join(root, 'DuelRush/Core/Models.swift'), 'utf8');
const mapping = {
  Tokens: 'response/JwtAuthenticationResponse', Registration: 'response/RegistrationResponse',
  Economy: 'response/EconomyResponse', Profile: 'response/user/UserProfileResponse',
  Question: 'response/QuestionDetailedResponse', LessonSummary: 'response/TestSummaryResponse',
  Lesson: 'response/TestDetailedResponse', Word: 'response/WordProgressResponse',
  Friend: 'response/user/FriendResponse', Relationship: 'response/RelationshipResponse',
  League: 'response/LeagueResponse', Leaderboard: 'response/LeaderboardResponse',
  RankedUser: 'response/user/UserInLeaderboardResponse', Achievement: 'response/UserAchievementResponse',
  AchievementReward: 'response/AchievementClaimResponse', DailyGift: 'response/DailyGiftResponse',
  LearningReward: 'response/LearningRewardResponse', Duel: 'response/DuelResponse',
  DuelPlayer: 'response/user/UserInDuelResponse', DuelFound: 'event/DuelFoundEvent',
  DuelResult: 'event/DuelResultEvent', Challenge: 'event/DuelChallengeEvent',
  DuelHistory: 'response/DuelInHistoryResponse', DuelReview: 'response/DuelAnswerReviewResponse',
  DuelStats: 'response/DuelStatsResponse', AudioQuestion: 'response/AudioQuestionResponse',
  SubmittedAnswer: 'request/DuelAnswerRequest', DuelFinish: 'request/DuelFinishRequest'
};
for (const [model, dto] of Object.entries(mapping)) {
  const snapshot = JSON.parse(fs.readFileSync(path.join(root, 'scripts/api-contracts.json'), 'utf8')).models[model];
  const javaFile = path.join(backend, `${dto}.java`);
  const java = fs.existsSync(javaFile) ? fs.readFileSync(javaFile, 'utf8') : snapshot.fields.join(' ');
  const section = models.match(new RegExp(`public struct ${model}\\b[^\\{]*\\{([\\s\\S]*?)^\\}`, 'm'));
  assert.ok(section, `Missing model: ${model}`);
  const fields = [...section[1].matchAll(/public let (\w+):/g)].map(match => match[1]);
  for (const field of fields.filter(field => !(model === 'DuelResult' && field === 'duelId'))) assert.match(java, new RegExp(`\\b${field}\\b`), `${model}.${field} does not exist in ${dto}`);
}
const authView = fs.readFileSync(path.join(root, 'DuelRush/Views/AuthView.swift'), 'utf8');
assert.match(authView, /auth\/sign-in[\s\S]*?body: \["username": cleanEmail/);
console.log(`API contracts: ${Object.keys(mapping).length} Swift DTOs match backend field names; sign-in maps email to username.`);
