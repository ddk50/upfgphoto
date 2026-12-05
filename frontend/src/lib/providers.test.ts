import { describe, expect, it } from "vitest"
import { providerChips } from "./providers"

const labels = (providers: string[]) => providerChips(providers).map((c) => c.label)

describe("管理画面のログイン手段表示 (ADR-020)", () => {
  it("Google と紐付け済みなら旧 Twitter は「移行済み」(未移行と出さない)", () => {
    expect(labels(["google_oauth2", "twitter"])).toEqual(["Google", "Twitter (移行済み)"])
    expect(labels(["google_oauth2", "twitter2"])).toEqual(["Google", "Twitter (移行済み)"])
  })

  it("Twitter だけなら「未移行」", () => {
    expect(labels(["twitter"])).toEqual(["Twitter (未移行)"])
    expect(labels(["twitter2"])).toEqual(["Twitter (未移行)"])
  })

  it("Google だけ (新規ユーザ) なら Google のみ", () => {
    expect(labels(["google_oauth2"])).toEqual(["Google"])
  })
})
