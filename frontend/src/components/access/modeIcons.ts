import { CornerLeftUp, Link2, Lock, Users, type LucideIcon } from "lucide-react"
import type { EffectiveAccessMode } from "@/types"

// 公開範囲ごとのアイコン。表示箇所 (バッジ・設定ダイアログ・写真メタ) で必ずここを使う。
// everyone は「組織のメンバー全員」なので人物アイコン。地球儀は「ログイン不要で外部に公開」と
// 誤読され、guest (リンクで共有) と混同するため使わない
export const ACCESS_MODE_ICON: Record<EffectiveAccessMode, LucideIcon> = {
  everyone: Users,
  restricted: Lock,
  guest: Link2,
}

// 設定ダイアログの「親と同じ」(継承)
export const INHERIT_ICON: LucideIcon = CornerLeftUp
