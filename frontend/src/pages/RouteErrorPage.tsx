import { isRouteErrorResponse, useRouteError } from "react-router-dom"
import { AlertTriangle, RotateCw } from "lucide-react"
import { Button } from "@/components/ui/button"

// ルート全体の errorElement。描画中の例外で画面が真っ白 (React Router 既定の英語の開発者向け画面) に
// なるのを防ぐ。RootShell (セッション等の Provider) ごと落ちている前提なので、Context には依存しない。
// 主な発生源はブラウザの翻訳・拡張機能による DOM 書き換え (React と競合して insertBefore 等が失敗する)
export function RouteErrorPage() {
  const error = useRouteError()

  if (isRouteErrorResponse(error) && error.status === 404) {
    return (
      <ErrorLayout title="ページが見つかりません" description="URL が間違っているか、ページが移動した可能性があります。" />
    )
  }

  console.error(error)
  const detail = error instanceof Error ? `${error.name}: ${error.message}` : String(error)
  return (
    <ErrorLayout
      title="問題が発生しました"
      description="ページを再読み込みしてください。ブラウザの翻訳機能や拡張機能を使っている場合は、オフにすると直ることがあります。"
      detail={detail}
    />
  )
}

function ErrorLayout({ title, description, detail }: { title: string; description: string; detail?: string }) {
  return (
    <div className="flex min-h-svh items-center justify-center bg-background p-4">
      <div className="w-full max-w-sm space-y-5 text-center">
        <AlertTriangle className="mx-auto size-10 text-amber-500" />
        <div className="space-y-2">
          <h1 className="text-lg font-semibold">{title}</h1>
          <p className="text-sm text-muted-foreground">{description}</p>
        </div>
        <div className="flex justify-center gap-2">
          <Button onClick={() => window.location.reload()}>
            <RotateCw className="size-4" />
            <span>再読み込み</span>
          </Button>
          <Button variant="outline" asChild>
            <a href="/">ホームへ</a>
          </Button>
        </div>
        {detail && (
          <details className="text-left text-xs text-muted-foreground">
            <summary className="cursor-pointer">エラーの詳細 (不具合の報告用)</summary>
            <pre className="mt-2 whitespace-pre-wrap break-all rounded-md bg-muted p-2">{detail}</pre>
          </details>
        )}
      </div>
    </div>
  )
}
