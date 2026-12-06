import { useCallback, useEffect, useState, type ReactNode } from "react"
import { toast } from "sonner"
import { Loader2, RotateCcw, Trash2 } from "lucide-react"
import { Button } from "@/components/ui/button"
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog"
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs"
import { UserAvatar } from "@/components/layout/UserAvatar"
import { useSession } from "@/contexts/SessionContext"
import { api, type TrashPhoto } from "@/lib/api"

export function TrashPage() {
  const { isAdmin } = useSession()
  const [photos, setPhotos] = useState<TrashPhoto[] | null>(null)
  const [retentionDays, setRetentionDays] = useState(30)
  const [purgeTarget, setPurgeTarget] = useState<TrashPhoto | null>(null)

  const load = useCallback(async () => {
    try {
      const result = await api.trash()
      setPhotos(result.photos)
      setRetentionDays(result.retentionDays)
    } catch {
      setPhotos([])
    }
  }, [])

  useEffect(() => {
    void load()
  }, [load])

  if (!photos) {
    return (
      <div className="flex justify-center py-24 text-muted-foreground">
        <Loader2 className="size-6 animate-spin" />
      </div>
    )
  }

  const handleRestore = async (photo: TrashPhoto) => {
    try {
      await api.restoreFromTrash(photo.id)
      toast.success(`「${photo.title}」を復元しました${photo.isMine ? "" : `（${photo.uploaderName} さんの写真）`}`)
      void load()
    } catch {
      toast.error("復元に失敗しました")
    }
  }

  const handlePurge = async () => {
    if (!purgeTarget) return
    try {
      await api.purgeFromTrash(purgeTarget.id)
      toast.success(`「${purgeTarget.title}」を完全に削除しました`)
      setPurgeTarget(null)
      void load()
    } catch {
      toast.error("削除に失敗しました")
    }
  }

  const tile = (p: TrashPhoto) => (
    <TrashTile key={p.id} photo={p} onRestore={() => void handleRestore(p)} onPurge={() => setPurgeTarget(p)} />
  )
  const mine = photos.filter((p) => p.isMine)
  const others = photos.filter((p) => !p.isMine)

  return (
    <div className="space-y-8">
      <header className="space-y-2">
        <div className="flex items-center gap-2">
          <Trash2 className="size-5 text-muted-foreground" />
          <h1 className="text-2xl sm:text-3xl font-semibold tracking-tight">ゴミ箱</h1>
        </div>
        <p className="text-sm text-muted-foreground">
          削除した写真は {retentionDays} 日間ここに残り、その後自動的に完全削除されます。
        </p>
      </header>

      {/* admin には全員分が返る。自分のゴミ箱と見分けがつくよう、他人の分は別タブに分けて
          アップロードした人ごとにまとめる。最初は必ず「自分」を開く */}
      {isAdmin ? (
        <Tabs defaultValue="mine" className="space-y-4">
          <TabsList>
            <TabsTrigger value="mine">
              自分
              <CountBadge count={mine.length} />
            </TabsTrigger>
            <TabsTrigger value="others">
              他のユーザ
              <CountBadge count={others.length} />
            </TabsTrigger>
          </TabsList>
          <TabsContent value="mine">
            {mine.length === 0 ? <EmptyTrash /> : <TrashGrid>{mine.map(tile)}</TrashGrid>}
          </TabsContent>
          <TabsContent value="others" className="space-y-8">
            <p className="text-sm text-muted-foreground">
              他のユーザが削除した写真です。管理者として表示しています（復元・完全削除もできます）。
            </p>
            {others.length === 0 ? (
              <EmptyTrash />
            ) : (
              groupByUploader(others).map((group) => (
                <section key={group[0].uploaderId} className="space-y-3">
                  <h2 className="flex items-center gap-2 text-sm font-medium">
                    <UserAvatar src={group[0].uploaderAvatarUrl} name={group[0].uploaderName ?? "?"} className="size-6" />
                    {group[0].uploaderName} さん
                    <span className="text-muted-foreground">・ {group.length} 枚</span>
                  </h2>
                  <TrashGrid>{group.map(tile)}</TrashGrid>
                </section>
              ))
            )}
          </TabsContent>
        </Tabs>
      ) : photos.length === 0 ? (
        <EmptyTrash />
      ) : (
        <TrashGrid>{photos.map(tile)}</TrashGrid>
      )}

      <Dialog open={!!purgeTarget} onOpenChange={(o) => !o && setPurgeTarget(null)}>
        <DialogContent className="sm:max-w-sm">
          <DialogHeader>
            <DialogTitle>完全に削除しますか？</DialogTitle>
            <DialogDescription>
              {purgeTarget && !purgeTarget.isMine && `${purgeTarget.uploaderName} さんの写真です。`}
              「{purgeTarget?.title}」を実ファイルごと今すぐ削除します。この操作は元に戻せません。
            </DialogDescription>
          </DialogHeader>
          <DialogFooter>
            <Button variant="ghost" onClick={() => setPurgeTarget(null)}>
              キャンセル
            </Button>
            <Button variant="destructive" onClick={() => void handlePurge()}>
              <Trash2 className="size-4" />
              完全に削除
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  )
}

function TrashTile({ photo: p, onRestore, onPurge }: { photo: TrashPhoto; onRestore: () => void; onPurge: () => void }) {
  return (
    <li className="space-y-2">
      <div className="relative aspect-square overflow-hidden rounded-md bg-muted">
        <img src={p.thumbnailUrl} alt={p.title} loading="lazy" className="size-full object-cover opacity-80" />
      </div>
      <div className="space-y-1 px-0.5">
        <p className="truncate text-xs font-medium">{p.title}</p>
        <p className="text-[11px] text-muted-foreground">{remainingLabel(p.purgeDeadline)}</p>
        <div className="flex gap-1.5 pt-0.5">
          <Button variant="outline" size="sm" className="h-7 flex-1 text-xs" onClick={onRestore}>
            <RotateCcw className="size-3" />
            復元
          </Button>
          <Button
            variant="outline"
            size="sm"
            aria-label="完全に削除"
            className="h-7 text-xs border-red-300 text-red-700 hover:bg-red-50 hover:text-red-800"
            onClick={onPurge}
          >
            <Trash2 className="size-3" />
          </Button>
        </div>
      </div>
    </li>
  )
}

function TrashGrid({ children }: { children: ReactNode }) {
  return <ul className="grid grid-cols-2 gap-4 sm:grid-cols-3 md:grid-cols-4 xl:grid-cols-5">{children}</ul>
}

function EmptyTrash() {
  return (
    <div className="rounded-2xl border bg-card p-12 text-center">
      <Trash2 className="mx-auto size-10 text-muted-foreground" />
      <p className="mt-4 text-sm text-muted-foreground">ゴミ箱は空です。</p>
    </div>
  )
}

function CountBadge({ count }: { count: number }) {
  return (
    <span className="ml-2 rounded bg-muted px-1.5 py-0.5 text-[10px] tabular-nums text-muted-foreground">{count}</span>
  )
}

// 返却順 (削除日時の新しい順) のまま、アップロードした人ごとにまとめる。グループの順は最初に現れた順
function groupByUploader(photos: TrashPhoto[]): TrashPhoto[][] {
  const groups = new Map<string, TrashPhoto[]>()
  for (const p of photos) {
    const group = groups.get(p.uploaderId)
    if (group) group.push(p)
    else groups.set(p.uploaderId, [p])
  }
  return [...groups.values()]
}

function remainingLabel(deadline: string): string {
  const days = Math.max(0, Math.ceil((new Date(deadline).getTime() - Date.now()) / 86_400_000))
  return days === 0 ? "まもなく完全削除" : `残り ${days} 日`
}
