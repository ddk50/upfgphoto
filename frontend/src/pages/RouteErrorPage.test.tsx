// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from "vitest"
import { cleanup, render, screen } from "@testing-library/react"
import { createMemoryRouter, RouterProvider } from "react-router-dom"
import { RouteErrorPage } from "./RouteErrorPage"

afterEach(() => {
  cleanup()
  vi.restoreAllMocks()
})

function Crash(): never {
  // ブラウザの翻訳と React が競合したときと同じ種類の例外
  throw new DOMException("The node before which the new node is to be inserted is not a child of this node.", "NotFoundError")
}

function renderAt(path: string) {
  const router = createMemoryRouter(
    [{ path: "/", ErrorBoundary: RouteErrorPage, children: [{ path: "crash", Component: Crash }] }],
    { initialEntries: [path] },
  )
  render(<RouterProvider router={router} />)
}

describe("画面が落ちたときのエラー画面", () => {
  it("描画中の例外は、英語の開発者向け画面ではなく日本語の案内と再読み込みボタンを出す", () => {
    vi.spyOn(console, "error").mockImplementation(() => {})
    renderAt("/crash")

    expect(screen.getByRole("heading", { name: "問題が発生しました" })).toBeTruthy()
    expect(screen.getByRole("button", { name: /再読み込み/ })).toBeTruthy()
    expect(screen.getByText(/NotFoundError/)).toBeTruthy() // 不具合報告用の詳細
    expect(screen.queryByText(/Unexpected Application Error/)).toBeNull()
  })

  it("存在しない URL は「ページが見つかりません」", () => {
    renderAt("/no-such-page")
    expect(screen.getByRole("heading", { name: "ページが見つかりません" })).toBeTruthy()
  })
})
