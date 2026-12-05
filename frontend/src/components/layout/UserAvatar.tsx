import { useState } from "react"
import { cn } from "@/lib/utils"

type UserAvatarProps = {
  src: string | null | undefined
  name: string
  /** 大きさ・枠線など。画像と頭文字の丸の両方に付く */
  className?: string
  /** 頭文字の文字サイズ (大きさに合わせて指定) */
  textClassName?: string
  title?: string
}

// ユーザのアイコン。URL が無い・読めない (旧システム由来の Twitter アイコンの 404 など) ときは
// 名前の頭文字の丸にする。アイコンを出す箇所は必ずこれを使う (壊れた画像を並べないため)
export function UserAvatar({ src, name, className, textClassName = "text-xs", title }: UserAvatarProps) {
  // 読めなかった URL を覚える (src が変われば新しい URL で読み直す)
  const [failedSrc, setFailedSrc] = useState<string | null>(null)

  if (src && src !== failedSrc) {
    return (
      <img
        src={src}
        alt={name}
        title={title}
        referrerPolicy="no-referrer"
        onError={() => setFailedSrc(src)}
        className={cn("shrink-0 rounded-full object-cover", className)}
      />
    )
  }
  return (
    <span
      role="img"
      aria-label={name}
      title={title}
      className={cn(
        "inline-flex shrink-0 select-none items-center justify-center rounded-full bg-muted font-medium text-muted-foreground",
        className,
        textClassName,
      )}
    >
      {initialOf(name)}
    </span>
  )
}

function initialOf(name: string): string {
  return Array.from(name.trim())[0]?.toUpperCase() ?? "?"
}
