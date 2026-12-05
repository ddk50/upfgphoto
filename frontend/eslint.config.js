import js from '@eslint/js'
import globals from 'globals'
import reactHooks from 'eslint-plugin-react-hooks'
import reactRefresh from 'eslint-plugin-react-refresh'
import tseslint from 'typescript-eslint'
import { defineConfig, globalIgnores } from 'eslint/config'

export default defineConfig([
  globalIgnores(['dist']),
  {
    files: ['**/*.{ts,tsx}'],
    extends: [
      js.configs.recommended,
      tseslint.configs.recommended,
      reactHooks.configs.flat.recommended,
      reactRefresh.configs.vite,
    ],
    languageOptions: {
      globals: globals.browser,
    },
    rules: {
      // 「effect 内で非同期に読み込んで setState」は各ページの標準的なデータ取得パターン。
      // React Compiler 前提の厳しい方針なので、既存コードは警告に留める (書き換えは別途判断)
      'react-hooks/set-state-in-effect': 'warn',
    },
  },
  {
    // shadcn のひな形 (variants の併置) と Context (Provider + hook の併置) は
    // 慣習的にコンポーネント以外も export する。Fast Refresh の最適化指摘なので対象外
    files: ['src/components/ui/**/*.tsx', 'src/contexts/**/*.tsx'],
    rules: {
      'react-refresh/only-export-components': 'off',
    },
  },
])
