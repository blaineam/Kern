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
      description: 'App target + KernTests on simulator',
    },
    'content-tools': {
      type: 'cmd', cmd: 'python3',
      args: ['Tools/validate_resonance.py'],
      description: 'Every resonance word is playable in the shipped DAWG',
    },
  },
  release: { requireGreen: ['core', 'ios', 'content-tools'] },
};
