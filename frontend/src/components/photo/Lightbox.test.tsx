// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest"
import { cleanup, render, screen } from "@testing-library/react"
import type { Photo } from "@/types"
import { Lightbox } from "./Lightbox"

const photo = (downloadUrl?: string): Photo => ({
  id: "1",
  uploaderId: "1",
  url: "/api/v1/photos/1/image?variant=large",
  thumbnailUrl: "/api/v1/photos/1/image?variant=small",
  downloadUrl,
  path: "/a/1.jpg",
  title: "花火",
  takenAt: "2026-08-11T09:30:00+09:00",
  width: 0,
  height: 0,
})

beforeEach(() => {
  // useMediaQuery 用 (jsdom 未実装)
  vi.stubGlobal("matchMedia", (query: string) => ({
    matches: false,
    media: query,
    addEventListener: () => {},
    removeEventListener: () => {},
  }))
})
afterEach(() => {
  cleanup()
  vi.unstubAllGlobals()
})

const renderLightbox = (p: Photo) =>
  render(<Lightbox photos={[p]} index={0} onIndexChange={() => {}} onClose={() => {}} />)

describe("ライトボックスのダウンロードボタン", () => {
  it("原本を保存用 URL で落とすリンクを、情報ボタンの左に出す", () => {
    renderLightbox(photo("/api/v1/photos/1/image?variant=original&download=1"))

    const link = screen.getByRole("link", { name: "ダウンロード" })
    expect(link.getAttribute("href")).toBe("/api/v1/photos/1/image?variant=original&download=1")
    expect(link.hasAttribute("download")).toBe(true)
    // 並び: ダウンロード → 情報 → 閉じる
    const info = screen.getByRole("button", { name: "情報を見る" })
    expect(link.compareDocumentPosition(info) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()
  })

  it("画像の無い写真 (downloadUrl なし) には出さない", () => {
    renderLightbox(photo(undefined))
    expect(screen.queryByRole("link", { name: "ダウンロード" })).toBeNull()
  })
})
