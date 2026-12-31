import { createHash } from 'node:crypto';
import { homedir } from 'node:os';
import { dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

// Build products live under ~/Library (persistent), not Soren's /tmp default, which
// does not survive a reboot and forces a cold rebuild every time. Like Soren's own
// default, a checkout outside ~/Documents (an agent's git worktree) gets its own
// folders, so two checkouts never lock each other's build database.
const here = dirname(fileURLToPath(import.meta.url));
const tag = here.startsWith(`${homedir()}/Documents/`)
  ? '' : `-wt-${createHash('sha1').update(here).digest('hex').slice(0, 8)}`;
const dd = (suite) => `${homedir()}/Library/Developer/Xcode/DerivedData/soren-kern-${suite}${tag}`;

// QA gates for Kern — resolved by: node ../_shared/soren/soren.mjs run Kern
// The screenshot capture rig stays deliberately undeclared: soren's bare
// `run Kern` executes EVERY declared suite, and captures aren't a release gate.
export default {
  name: 'Kern',
  github: { repo: 'blaineam/Kern', workflow: 'pipeline.yml' },
  suites: {
    // Focused checks for the paywall change (.github/pipeline.json): purchases, restores, earlier buyers, the paywall.
    'wave-unit': {
      type: 'xcodebuild-test', project: 'Kern.xcodeproj', scheme: 'Kern',
      destination: 'platform=iOS Simulator,name=Wave iPhone', xcodegen: true, buildGroup: 'app',
      extraArgs: ['-only-testing:KernTests/WorldPackRulesTests', '-only-testing:KernTests/FreePackClaimTests', '-only-testing:KernTests/WorldPackStoreTests', '-only-testing:KernTests/WorldPackMultiplayerTests', '-only-testing:KernTests/PlayerWonAccessTests', '-only-testing:KernTests/WorldPackIntegrationTests', '-only-testing:KernTests/LifetimeUnlockTests', '-only-testing:KernTests/PurchaseFlowTests', '-collect-test-diagnostics', 'never'],
      description: 'Purchases, restores, earlier buyers, plan registry',
    },
    'wave-ui-iphone': {
      type: 'xcodebuild-test', project: 'Kern.xcodeproj', scheme: 'KernUI',
      destination: 'platform=iOS Simulator,name=Wave iPhone', xcodegen: true, buildGroup: 'ui',
      extraArgs: ['-only-testing:KernUITests/WorldPackUITests', '-only-testing:KernUITests/ReviewShotUITests', '-collect-test-diagnostics', 'never'],
      description: 'Paywall on iPhone',
    },
    'wave-ui-ipad': {
      type: 'xcodebuild-test', project: 'Kern.xcodeproj', scheme: 'KernUI',
      destination: 'platform=iOS Simulator,name=Wave iPad', xcodegen: true, buildGroup: 'ui',
      extraArgs: ['-only-testing:KernUITests/WorldPackUITests', '-collect-test-diagnostics', 'never'],
      description: 'Paywall on iPad',
    },
    // The shared plans package has no run of its own, so it is tested here.
    'suite-package': { type: 'cmd', cmd: 'swift', args: ['test'], cwd: '../_shared/MillerSuite', description: 'MillerSuite package tests' },
    'wave-upgrade': { type: 'cmd', cmd: 'scripts/upgrade-check.sh', description: 'Opens over the data of the build before this change' },
    // Store screenshots through Hank (iPhone, English): Hank boots/queues the simulator, pins the status bar, and rejects
    // leaked status bars, unsettled frames and blank frames. Any failed frame fails the suite.
    screenshots: { type: 'cmd', cmd: 'Tools/capture_screenshots_hank.sh', env: { CAP_DEVICES: 'iphone-6.9', CAP_LOCALES: '', HANK_SHOTS_OUT: 'soren-artifacts/hank-shots', KERN_SHOTS_OUT: 'soren-artifacts/hank-shots', SHOTS_DIR: 'soren-artifacts/hank-shots' }, description: 'Hank-driven iPhone store screenshots with capture guards', tags: ['screenshots'] },
    'screenshots-duo': { type: 'cmd', cmd: 'Tools/capture_duo_hank.sh', env: { CAP_LOCALES: '', HANK_SHOTS_OUT: 'soren-artifacts/hank-shots-duo', KERN_SHOTS_OUT: 'soren-artifacts/hank-shots-duo', HANK_DUO_OUT: 'soren-artifacts/hank-shots-duo' }, description: 'iPhone Duo cover + inner panels; Hank folds and unfolds the simulator', tags: ['duo'] },
    core: {
      type: 'cmd', cmd: 'swift',
      args: ['test', '--scratch-path', `${homedir()}/Library/Caches/soren-kern-core-build${tag}`],
      cwd: 'KernCore',
      description: 'Engine: dictionary, generators, solvers, scoring, worlds',
      tags: ['regression'],
    },
    // Ultimate Lifetime + Redeem offer code: ids that must match App Store Connect, Ultimate-only, the card hidden until the
    // store returns the product, and the nine-language copy. Fast; also part of `ios`.
    lifetime: {
      type: 'xcodebuild-test',
      project: 'Kern.xcodeproj', scheme: 'Kern',
      destination: `platform=iOS Simulator,name=iPhone 17 Pro,OS=${process.env.GITHUB_ACTIONS ? 'latest' : '27.0'}`,
      xcodegen: true,
      derivedDataPath: dd('ios'),
      extraArgs: ['-only-testing:KernTests/LifetimeUnlockTests', '-collect-test-diagnostics', 'never'],
      description: 'Ultimate Lifetime card + offer-code plumbing (LifetimeUnlockTests)',
      tags: ['regression'],
    },
    // Run before ios: a new simulator's first StoreKit test process cannot buy. Its own build folder, so the unit
    // suite's coverage report is not changed by it.
    'storekit-prime': {
      type: 'xcodebuild-test', project: 'Kern.xcodeproj', scheme: 'Kern',
      destination: `platform=iOS Simulator,name=iPhone 17 Pro,OS=${process.env.GITHUB_ACTIONS ? 'latest' : '27.0'}`, xcodegen: true,
      derivedDataPath: `${process.env.HOME}/Library/Developer/Xcode/DerivedData/soren-kern-prime`,
      extraArgs: ['-only-testing:KernTests/StoreKitPrimeTests', '-collect-test-diagnostics', 'never'],
      description: 'Opens the local StoreKit store once on a new simulator',
    },

    ios: {
      type: 'xcodebuild-test',
      project: 'Kern.xcodeproj', scheme: 'Kern',
      // OS pinned: two runtimes can each have a booted "iPhone 17 Pro".
      destination: `platform=iOS Simulator,name=iPhone 17 Pro,OS=${process.env.GITHUB_ACTIONS ? 'latest' : '27.0'}`,
      xcodegen: true,
      derivedDataPath: dd('ios'),
      // MillerKit is a vendored package; the figure is Kern.app's own code. Ratchet up, never down;
      // measured 61.7% 2026-10-13 (177 tests).
      coverageExclude: ['MillerKit', 'TetherKit'], // TetherKit is the vendored cross-play package
      coverageFloor: 61,
      description: 'App target + KernTests on simulator: GameSession submit/hints/finish per mode, '
        + 'daily snapshot restore, record book + Game Center mirror, drag model, shuffler, FX/SFX',
      tags: ['regression'],
    },
    // XCUITest suites (scheme KernUI → KernUITests). The app runs in its DEBUG-only
    // -UITestMode (Kern/App/UITestMode.swift): wiped/seeded defaults, a pinned board day,
    // Game Center stubbed, still scenery. Not in release.requireGreen yet.
    //
    // Each runs on a DEDICATED simulator, booted for the suite and shut down after it:
    // other projects' UI suites drive the shared "iPhone 17 Pro" at the same time, and a
    // second app taking the screen mid-test fails taps for reasons unrelated to Kern.
    // Create them once (iOS 27.0 runtime):
    //   xcrun simctl create "Kern UI iPhone 17 Pro" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro com.apple.CoreSimulator.SimRuntime.iOS-27-0
    //   xcrun simctl create "Kern UI iPad Pro 13-inch (M5)" com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch-M5-12GB com.apple.CoreSimulator.SimRuntime.iOS-27-0
    'review-shot': {
      type: 'xcodebuild-test',
      project: 'Kern.xcodeproj', scheme: 'KernUI',
      destination: `platform=iOS Simulator,name=Kern UI iPhone 17 Pro,OS=${process.env.GITHUB_ACTIONS ? 'latest' : '27.0'}`,
      shutdownSimulator: true,
      extraArgs: ['-collect-test-diagnostics', 'never', '-only-testing:KernUITests/ReviewShotUITests'],
      xcodegen: true,
      derivedDataPath: dd('review-shot'),
      description: 'App Review screenshot of the Ultimate Lifetime purchase, from the StoreKit configuration',
      tags: ['review'],
    },
    'ui-iphone': {
      type: 'xcodebuild-test',
      project: 'Kern.xcodeproj', scheme: 'KernUI',
      destination: `platform=iOS Simulator,name=Kern UI iPhone 17 Pro,OS=${process.env.GITHUB_ACTIONS ? 'latest' : '27.0'}`,
      shutdownSimulator: true,
      // A simulator-side crash otherwise stalls the run 10 minutes collecting diagnostics.
      extraArgs: ['-collect-test-diagnostics', 'never'],
      xcodegen: true,
      derivedDataPath: dd('ui-iphone'),
      description: 'XCUITest on iPhone: home + world picker, settings, tutorials, pause, '
        + 'Wheel/Search/Chain play (real Search + Chain drags), completion card, '
        + 'definitions, endless play, relaunch persistence',
      tags: ['regression', 'ui'],
    },
    'ui-ipad': {
      type: 'xcodebuild-test',
      project: 'Kern.xcodeproj', scheme: 'KernUI',
      destination: `platform=iOS Simulator,name=Kern UI iPad Pro 13-inch (M5),OS=${process.env.GITHUB_ACTIONS ? 'latest' : '27.0'}`,
      shutdownSimulator: true,
      // A simulator-side crash otherwise stalls the run 10 minutes collecting diagnostics.
      extraArgs: ['-collect-test-diagnostics', 'never'],
      xcodegen: true,
      derivedDataPath: dd('ui-ipad'),
      description: 'XCUITest on iPad (the same binary the Mac runs as Designed for iPad): '
        + 'the iPhone flows plus landscape layout',
      tags: ['regression', 'ui'],
    },
    'content-tools': {
      type: 'cmd', cmd: 'python3',
      args: ['Tools/validate_resonance.py'],
      description: 'Every resonance word is playable in the shipped DAWG',
    },
    'core-coverage': {
      type: 'cmd', cmd: './scripts/coverage-check.sh',
      description: 'KernCore line-coverage ratchet (>= 97.5%; measured 98.0%)',
      tags: ['regression'],
    },
    l10n: {
      type: 'cmd', cmd: 'python3',
      args: ['scripts/check_xcstrings.py'],
      description: 'String Catalog complete in all 8 shipped locales, specifiers match, '
        + 'no UI literal missing from the catalog (the 1.1.1 untranslated-keys regression)',
      tags: ['regression'],
    },
  },
  release: { requireGreen: ['core', 'ios', 'lifetime', 'content-tools', 'core-coverage', 'l10n'] },
};
