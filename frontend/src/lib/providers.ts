// 管理画面のログイン手段チップ (ADR-020)。紐付け済みでも旧 Twitter identity は残るため、
// 「未移行」かどうかは Twitter identity 単体ではなく、同じユーザに Google identity があるかで決まる
export type ProviderChip = { key: string; label: string; tone: "google" | "migrated" | "pending" }

const TWITTER_PROVIDERS = ["twitter", "twitter2"] // 旧システムで provider 名が 2 種類混在していた

export function providerChips(providers: string[]): ProviderChip[] {
  const hasGoogle = providers.includes("google_oauth2")
  const hasTwitter = providers.some((p) => TWITTER_PROVIDERS.includes(p))
  const chips: ProviderChip[] = []
  if (hasGoogle) chips.push({ key: "google", label: "Google", tone: "google" })
  if (hasTwitter) {
    chips.push(
      hasGoogle
        ? { key: "twitter", label: "Twitter (移行済み)", tone: "migrated" }
        : { key: "twitter", label: "Twitter (未移行)", tone: "pending" },
    )
  }
  return chips
}
