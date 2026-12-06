// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from "vitest"
import { cleanup, fireEvent, render, screen } from "@testing-library/react"
import { LoginPage } from "./LoginPage"

vi.mock("@/contexts/SessionContext", () => ({ useSession: () => ({ devLogin: vi.fn() }) }))
vi.mock("@/lib/api", () => ({ api: { me: () => new Promise(() => {}) } })) // 押下後は読み込み中のまま

afterEach(cleanup)

// Chrome の翻訳と同じく、テキストノードを <font> に包み替える
function translateTextNodes(root: Element) {
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT)
  const nodes: Text[] = []
  while (walker.nextNode()) nodes.push(walker.currentNode as Text)
  for (const node of nodes) {
    if (!node.textContent?.trim()) continue
    const font = document.createElement("font")
    font.textContent = node.textContent
    node.replaceWith(font)
  }
}

describe("ログイン画面", () => {
  it("ブラウザの翻訳で文字が差し替えられていても、Google ログインを押して画面が落ちない", () => {
    render(<LoginPage />)
    const button = screen.getByRole("button", { name: /Google でログイン/ })
    translateTextNodes(button)

    // 押すとアイコンが読み込み中に切り替わる。修正前はここで insertBefore の NotFoundError になり、
    // React が画面ごと捨てる (ボタンが消える)
    fireEvent.submit(button.closest("form")!)

    const after = screen.getByRole("button", { name: /Google でログイン/ })
    expect((after as HTMLButtonElement).disabled).toBe(true)
    expect(after.querySelector(".animate-spin")).not.toBeNull()
  })
})
