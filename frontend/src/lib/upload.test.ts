import { describe, expect, it } from "vitest"
import { buildAutoFolderPath } from "./upload"

describe("自動振り分けの保存先 (ADR-014)", () => {
  it("/yyyy年/mm月/dd日 で、月日はゼロ埋めする (backend の PhotoUploader.auto_folder_path と同じ形式)", () => {
    expect(buildAutoFolderPath(new Date(2026, 7, 1))).toBe("/2026年/08月/01日")
    expect(buildAutoFolderPath(new Date(2026, 11, 25))).toBe("/2026年/12月/25日")
  })
})
