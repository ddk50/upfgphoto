// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from "vitest"
import { cleanup, fireEvent, render, screen, within } from "@testing-library/react"
import type { TrashPhoto } from "@/lib/api"
import { TrashPage } from "./TrashPage"

const trashed = (id: string, title: string, uploaderId: string, uploaderName: string, isMine: boolean): TrashPhoto => ({
  id,
  uploaderId,
  uploaderName,
  url: `/p/${id}`,
  thumbnailUrl: `/p/${id}`,
  path: `/a/${title}.jpg`,
  title,
  takenAt: "2026-12-01T10:00:00+09:00",
  width: 0,
  height: 0,
  isMine,
  canDelete: true,
  effectiveMode: "everyone",
  deletedAt: "2026-12-06T00:00:00+09:00",
  purgeDeadline: "2027-01-05T00:00:00+09:00",
})

// admin には全員分が削除日時の新しい順で返る (自分の写真と他人の写真が混ざる)
const photos = [
  trashed("1", "他人A-1", "20", "aoyama", false),
  trashed("2", "自分-1", "1", "tatarou", true),
  trashed("3", "他人B-1", "30", "yutori", false),
  trashed("4", "他人A-2", "20", "aoyama", false),
]

const session = vi.hoisted(() => ({ isAdmin: true }))
vi.mock("@/contexts/SessionContext", () => ({ useSession: () => session }))
vi.mock("@/lib/api", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@/lib/api")>()
  return { ...actual, api: { ...actual.api, trash: vi.fn(async () => ({ retentionDays: 30, photos })) } }
})

afterEach(cleanup)

const shownTitles = () => screen.queryAllByRole("listitem").map((li) => within(li).getByRole("img").getAttribute("alt"))

describe("ゴミ箱: admin は自分の写真と他のユーザの写真をタブで分けて見る (ADR-022)", () => {
  it("最初は「自分」タブで、自分の写真だけが並ぶ", async () => {
    session.isAdmin = true
    render(<TrashPage />)

    expect(await screen.findByRole("tab", { name: /自分/, selected: true })).toBeTruthy()
    expect(shownTitles()).toEqual(["自分-1"])
  })

  it("「他のユーザ」タブでは、アップロードした人ごとにまとまって並ぶ", async () => {
    session.isAdmin = true
    render(<TrashPage />)
    // Radix の Tabs は左ボタンの mousedown で切り替わる
    fireEvent.mouseDown(await screen.findByRole("tab", { name: /他のユーザ/ }), { button: 0 })

    const sections = screen.getAllByRole("heading", { level: 2 }).map((h) => h.closest("section")!)
    expect(sections.map((s) => within(s).getByRole("heading").textContent)).toEqual([
      expect.stringContaining("aoyama さん・ 2 枚"),
      expect.stringContaining("yutori さん・ 1 枚"),
    ])
    expect(sections.map((s) => within(s).getAllByRole("listitem").map((li) => within(li).getByRole("img").getAttribute("alt")))).toEqual([
      ["他人A-1", "他人A-2"],
      ["他人B-1"],
    ])
    expect(shownTitles()).not.toContain("自分-1")
  })

  it("admin 以外はタブを出さない (返るのは自分の写真だけ)", async () => {
    session.isAdmin = false
    render(<TrashPage />)

    await screen.findAllByRole("listitem")
    expect(screen.queryByRole("tab")).toBeNull()
  })
})
