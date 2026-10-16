module.exports = {
  preset: 'jest-expo',
  testMatch: ['**/__tests__/*.screen-test.tsx'],
  transformIgnorePatterns: ['node_modules/(?!(.pnpm|(jest-)?react-native|@react-native(-community)?|expo(nent)?|@expo(nent)?/.*|@react-navigation/.*|react-native-safe-area-context|standard-navigation))'],
  moduleNameMapper: {'^@crick-routes/core/(.*)$':'<rootDir>/../packages/core/$1'},
  maxWorkers: 1,
  // The first test in a cold run also pays for transforming the app; 5 s was too tight under load.
  testTimeout: 20000,
};
