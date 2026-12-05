// @vitest-environment jsdom
import { afterEach, describe, expect, it } from "vitest"
import { cleanup, fireEvent, render, screen } from "@testing-library/react"
import { UserAvatar } from "./UserAvatar"

afterEach(cleanup)

describe("ユーザアイコン", () => {
  it("画像が読めなければ (旧 Twitter アイコンの 404 など) 名前の頭文字の丸に切り替わる", () => {
    render(<UserAvatar src="https://pbs.twimg.com/profile_images/1/x_normal.jpg" name="tatarou" />)
    const img = screen.getByRole("img", { name: "tatarou" })
    expect(img.tagName).toBe("IMG")

    fireEvent.error(img)

    const fallback = screen.getByRole("img", { name: "tatarou" })
    expect(fallback.tagName).toBe("SPAN")
    expect(fallback.textContent).toBe("T")
  })

  it("URL が無ければ最初から頭文字 (日本語名は 1 文字目)", () => {
    render(<UserAvatar src={null} name="高橋" />)
    expect(screen.getByRole("img", { name: "高橋" }).textContent).toBe("高")
  })

  it("別の URL に変われば読み直す (一度失敗した URL だけを諦める)", () => {
    const { rerender } = render(<UserAvatar src="https://example.com/dead.jpg" name="a" />)
    fireEvent.error(screen.getByRole("img", { name: "a" }))
    rerender(<UserAvatar src="https://lh3.googleusercontent.com/a/new" name="a" />)
    expect(screen.getByRole("img", { name: "a" }).tagName).toBe("IMG")
  })
})
