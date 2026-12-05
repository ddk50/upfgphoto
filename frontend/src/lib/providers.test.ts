import { describe, expect, it } from "vitest"
import { migrationStatus } from "./providers"

describe("管理画面の移行状態 (ADR-020)", () => {
  it("Google と紐付け済みなら旧 Twitter identity が残っていても「移行済み」", () => {
    expect(migrationStatus(["google_oauth2", "twitter"])).toBe("migrated")
    expect(migrationStatus(["google_oauth2", "twitter2"])).toBe("migrated")
  })

  it("旧 Twitter だけなら「未移行」", () => {
    expect(migrationStatus(["twitter"])).toBe("pending")
    expect(migrationStatus(["twitter2"])).toBe("pending")
  })

  it("Google だけ (旧アカウントの無い新規ユーザ) なら「新規」", () => {
    expect(migrationStatus(["google_oauth2"])).toBe("new")
  })
})
