// Security audit scope — resolved by: knox audit Kern
export default {
  project: 'Kern', root: '.',
  scope: [
    'KernCore/Sources/KernCore/WordDictionary.swift',   // binary resource parsing
    'KernCore/Sources/KernCore/Worlds.swift',           // bundled text parsing
    'Kern/App/RootView.swift',                          // launch-argument routing
    'Kern/Meta/GameCenterService.swift',                // the only network surface
  ],
  focusAreas: ['input-validation', 'platform', 'privacy', 'business-logic'],
  threatModel: `
Fully offline word game: no backend, no accounts, no analytics, no third-party
SDKs beyond MillerKit (static suite kit). The only network surface is GameKit,
system-managed. Untrusted inputs are limited to bundled resources (DAWG binary,
resonance text) which ship inside the signed app, and launch arguments (the
screenshot router — side-effect-free by design). Crown jewels: nothing — no
user data exists beyond local defaults (scores, settings).`,
  acceptedRisks: [
    { id: 'accepted.no-backend-no-accounts', note: 'By design; privacy pillar.' },
    { id: 'accepted.local-defaults-not-tamper-proof', note: 'A player editing their own device defaults only affects their own local stats; Game Center scores are recomputed submissions, and cheating your own offline game is not a defended threat.' },
  ],
  contextDocs: ['README.md', 'docs/DESIGN.md'],
};
