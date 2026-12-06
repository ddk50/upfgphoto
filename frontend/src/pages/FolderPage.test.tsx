// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest"
import { cleanup, fireEvent, render, screen, within } from "@testing-library/react"
import { MemoryRouter } from "react-router-dom"
import { TooltipProvider } from "@/components/ui/tooltip"
import type { AdaptedPhoto, FolderView } from "@/lib/api"
import type { FolderNode } from "@/types"
import { FolderPage } from "./FolderPage"

// 「皇室アルバム」型: 子フォルダと直下の写真が混在するフォルダ。
// 名前は並びが一目で分かるよう五十音 (ja の照合順) にしている
const folder = (name: string, latestTakenAt: string): FolderNode => ({
  name,
  path: `/アルバム/${name}`,
  children: [],
  photos: [],
  descendantPhotoCount: 10,
  latestTakenAt,
})

const photo = (id: string, title: string, takenAt: string): AdaptedPhoto => ({
  id,
  uploaderId: "1",
  url: `/p/${id}`,
  thumbnailUrl: `/p/${id}`,
  path: `/アルバム/${title}.jpg`,
  title,
  takenAt,
  width: 0,
  height: 0,
  uploaderName: "tatarou",
  isMine: true,
  canDelete: true,
  effectiveMode: "everyone",
})

// サーバの返却順 (フォルダは名前順・写真は撮影日時の新しい順) とは別の順になるよう日時を振る
const view: FolderView = {
  path: "/アルバム",
  name: "アルバム",
  breadcrumb: ["/", "/アルバム"],
  folders: [
    folder("あさま", "2015-08-01T10:00:00+09:00"),
    folder("いしがき", "2016-03-01T10:00:00+09:00"),
    folder("うみ", "2014-05-01T10:00:00+09:00"),
  ],
  childInfo: {},
  photos: [
    photo("1", "くも", "2016-01-01T10:00:00+09:00"),
    photo("2", "かざん", "2015-11-01T10:00:00+09:00"),
    photo("3", "きく", "2014-10-01T10:00:00+09:00"),
  ],
  access: { mode: "everyone", source: "/" } as FolderView["access"],
  ownerName: null,
  ownerAvatarUrl: null,
  isOwner: true,
  canEditAccess: true,
  editBlocker: null,
}

let currentView: FolderView = view

vi.mock("@/contexts/SessionContext", () => ({ useSession: () => ({ isAdmin: false }) }))
vi.mock("@/lib/api", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@/lib/api")>()
  return { ...actual, api: { ...actual.api, folder: vi.fn(async () => currentView) } }
})

beforeEach(() => {
  localStorage.setItem("uprun:photoView", "list")
  vi.spyOn(window, "scrollTo").mockImplementation(() => {}) // useScrollMemory (jsdom 未実装)
})
afterEach(() => {
  cleanup()
  localStorage.clear()
  currentView = view
})

async function renderListView() {
  render(
    <MemoryRouter>
      <TooltipProvider>
        <FolderPage path="/アルバム" />
      </TooltipProvider>
    </MemoryRouter>,
  )
  await screen.findByRole("table")
}

// 表の上から順に、各行のタイトル列 (フォルダは名前、写真はタイトル) を読む
function rowTitles(): string[] {
  const [, ...rows] = within(screen.getByRole("table")).getAllByRole("row")
  return rows.map((row) => {
    const titleCell = within(row).getAllByRole("cell")[1]
    return (titleCell.querySelector(".truncate")?.textContent ?? "").trim()
  })
}

const clickHeader = (label: string) => fireEvent.click(screen.getByRole("button", { name: `${label}でソート` }))

describe("詳細リスト: フォルダと写真が混在するフォルダの列ソート", () => {
  it("ソート前はサーバの返却順 (フォルダが上、写真が下)", async () => {
    await renderListView()
    expect(rowTitles()).toEqual(["あさま", "いしがき", "うみ", "くも", "かざん", "きく"])
  })

  it("タイトル列: フォルダも写真もそれぞれ名前順に並び替わり、フォルダは常に写真より上", async () => {
    await renderListView()

    clickHeader("タイトル") // 昇順
    expect(rowTitles()).toEqual(["あさま", "いしがき", "うみ", "かざん", "きく", "くも"])

    clickHeader("タイトル") // 降順
    expect(rowTitles()).toEqual(["うみ", "いしがき", "あさま", "くも", "きく", "かざん"])
  })

  it("撮影日時列: フォルダは配下の最新の撮影日時、写真は撮影日時で並び替わり、フォルダは常に写真より上", async () => {
    await renderListView()

    clickHeader("撮影日時") // 昇順 (古い順)
    expect(rowTitles()).toEqual(["うみ", "あさま", "いしがき", "きく", "かざん", "くも"])

    clickHeader("撮影日時") // 降順 (新しい順)
    expect(rowTitles()).toEqual(["いしがき", "あさま", "うみ", "くも", "かざん", "きく"])
  })
})

describe("「自分のだけ」ボタン: 直下に写真があれば常に出る", () => {
  const renderFolder = async (url = "/") => {
    render(
      <MemoryRouter initialEntries={[url]}>
        <TooltipProvider>
          <FolderPage path="/アルバム" />
        </TooltipProvider>
      </MemoryRouter>,
    )
    await screen.findByRole("heading", { name: "アルバム" })
  }
  const ownedButton = () => screen.queryByRole("button", { name: /自分のだけ/ })

  it.each(["list", "grid"])("全部自分の写真でも出る (%s 表示)", async (mode) => {
    localStorage.setItem("uprun:photoView", mode)
    await renderFolder()
    expect(ownedButton()?.textContent).toContain("自分のだけ (3)")
  })

  it("自分の写真が 0 枚でも出るので、?owned=me の絞り込みを解除できる", async () => {
    currentView = { ...view, photos: view.photos.map((p) => ({ ...p, isMine: false })) }
    await renderFolder("/?owned=me")
    expect(rowTitles()).toEqual(["あさま", "いしがき", "うみ"])

    fireEvent.click(ownedButton()!)
    expect(rowTitles()).toEqual(["あさま", "いしがき", "うみ", "くも", "かざん", "きく"])
  })

  it("直下に写真が無ければ出ない (サブフォルダだけ)", async () => {
    currentView = { ...view, photos: [] }
    await renderFolder()
    expect(ownedButton()).toBeNull()
  })
})
