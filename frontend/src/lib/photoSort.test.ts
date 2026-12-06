import { describe, expect, it } from "vitest"
import { sortFolders } from "./photoSort"
import type { FolderNode } from "@/types"

const folder = (name: string, latestTakenAt: string | null): FolderNode => ({
  name,
  path: `/${name}`,
  children: [],
  photos: [],
  descendantPhotoCount: 1,
  latestTakenAt,
})

const names = (folders: FolderNode[]) => folders.map((f) => f.name)

describe("詳細リストのフォルダ行の並び", () => {
  const folders = [
    folder("長崎", "2015-08-01T10:00:00+09:00"),
    folder("石垣島", "2016-03-01T10:00:00+09:00"),
    folder("星空", null),
    folder("蕪島神社", "2014-05-01T10:00:00+09:00"),
  ]

  it("タイトル列ではフォルダ名で昇順・降順に並ぶ (写真だけでなくフォルダも並び替わる)", () => {
    const asc = names(sortFolders(folders, { key: "title", dir: "asc" }))
    expect(asc).toEqual([...asc].sort((a, b) => a.localeCompare(b, "ja")))
    expect(names(sortFolders(folders, { key: "title", dir: "desc" }))).toEqual([...asc].reverse())
  })

  it("撮影日時列では配下の最新の撮影日時で並び、日時の無いフォルダは昇降どちらでも末尾", () => {
    expect(names(sortFolders(folders, { key: "takenAt", dir: "asc" }))).toEqual(["蕪島神社", "長崎", "石垣島", "星空"])
    expect(names(sortFolders(folders, { key: "takenAt", dir: "desc" }))).toEqual(["石垣島", "長崎", "蕪島神社", "星空"])
  })

  it("ソート未指定ならサーバの返却順のまま", () => {
    expect(sortFolders(folders, null)).toBe(folders)
  })
})
