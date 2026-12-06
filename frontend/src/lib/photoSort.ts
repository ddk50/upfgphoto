import type { FolderNode, Photo } from "@/types"

// リスト表示の列ソート。null = サーバの返却順 (従来挙動)
export type PhotoSortKey = "title" | "takenAt"
export type PhotoSort = { key: PhotoSortKey; dir: "asc" | "desc" } | null

export function sortPhotos(photos: Photo[], sort: PhotoSort): Photo[] {
  if (!sort) return photos
  const sign = sort.dir === "asc" ? 1 : -1
  return [...photos].sort((a, b) => {
    if (sort.key === "title") return sign * a.title.localeCompare(b.title, "ja")
    return sign * (new Date(a.takenAt).getTime() - new Date(b.takenAt).getTime())
  })
}

// フォルダ行も同じ列で並べる (写真より上に置くのは変えない)。タイトル = フォルダ名、
// 撮影日時 = 配下の最新の撮影日時。日時の無いフォルダは昇降どちらでも末尾
export function sortFolders(folders: FolderNode[], sort: PhotoSort): FolderNode[] {
  if (!sort) return folders
  const sign = sort.dir === "asc" ? 1 : -1
  return [...folders].sort((a, b) => {
    if (sort.key === "title") return sign * a.name.localeCompare(b.name, "ja")
    const ta = a.latestTakenAt ? new Date(a.latestTakenAt).getTime() : null
    const tb = b.latestTakenAt ? new Date(b.latestTakenAt).getTime() : null
    if (ta === null || tb === null) return (ta === null ? 1 : 0) - (tb === null ? 1 : 0)
    return sign * (ta - tb)
  })
}

// 同じ列なら昇降を反転、別の列なら昇順から
export function nextSort(current: PhotoSort, key: PhotoSortKey): PhotoSort {
  if (current?.key === key) {
    return { key, dir: current.dir === "asc" ? "desc" : "asc" }
  }
  return { key, dir: "asc" }
}
