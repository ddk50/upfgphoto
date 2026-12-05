// 管理画面の移行状態チップ (ADR-020)。紐付け済みでも旧 Twitter identity は残るため、
// 「未移行」かどうかは Twitter identity 単体ではなく、同じユーザに Google identity があるかで決まる。
// 一覧でパッと見分けられるよう、1 ユーザにつき状態を 1 つだけ返す
export type MigrationStatus = "migrated" | "pending" | "new"

const TWITTER_PROVIDERS = ["twitter", "twitter2"] // 旧システムで provider 名が 2 種類混在していた

export const MIGRATION_LABEL: Record<MigrationStatus, string> = {
  migrated: "移行済み",
  pending: "未移行",
  new: "Google（新規）",
}

export function migrationStatus(providers: string[]): MigrationStatus | null {
  const hasGoogle = providers.includes("google_oauth2")
  const hasTwitter = providers.some((p) => TWITTER_PROVIDERS.includes(p))
  if (hasGoogle && hasTwitter) return "migrated"
  if (hasTwitter) return "pending"
  if (hasGoogle) return "new"
  return null
}
