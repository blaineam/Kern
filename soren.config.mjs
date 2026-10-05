// QA gates for Kern — resolved by: node ../_shared/soren/soren.mjs run Kern
// The screenshot capture rig stays deliberately undeclared: soren's bare
// `run Kern` executes EVERY declared suite, and captures aren't a release gate.
export default {
  name: 'Kern',
  suites: {
    core: {
      type: 'cmd', cmd: 'swift',
      args: ['test', '--scratch-path', '/tmp/kern-soren-build'],
      cwd: 'KernCore',
      description: 'Engine: dictionary, generators, solvers, scoring, worlds',
      tags: ['regression'],
    },
    ios: {
      type: 'xcodebuild-test',
      project: 'Kern.xcodeproj', scheme: 'Kern',
      destination: 'platform=iOS Simulator,name=iPhone 17 Pro',
      xcodegen: true,
      description: 'App target + KernTests on simulator: GameSession submit/hints/finish per mode, '
        + 'daily snapshot restore, record book + Game Center mirror, drag model, shuffler, FX/SFX',
      tags: ['regression'],
    },
    'content-tools': {
      type: 'cmd', cmd: 'python3',
      args: ['Tools/validate_resonance.py'],
      description: 'Every resonance word is playable in the shipped DAWG',
    },
    'core-coverage': {
      type: 'cmd', cmd: './scripts/coverage-check.sh',
      description: 'KernCore line-coverage ratchet (>= 85%)',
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
  release: { requireGreen: ['core', 'ios', 'content-tools', 'core-coverage', 'l10n'] },
};
