#!/usr/bin/env bash
# リポジトリ直下の *.rs を1ファイルずつビルド・実行し、結果をMarkdownとHTMLのレポートに書き出す。
# レポートはPull request artifactsとして公開するため、ビルドに失敗したファイルがあっても両方のレポートを書き出してから終了コード1で終わる。
set -euo pipefail

out_dir=${1:?出力先のディレクトリを指定してください}
head_sha=${HEAD_SHA:-$(git rev-parse HEAD)}
run_url=${RUN_URL:-}

mkdir -p "$out_dir/bin"

html_escape() {
    sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

rustc_version=$(rustc --version)
failed_count=0
total_count=0
md_rows=""
md_outputs=""
html_rows=""

for src in *.rs; do
    total_count=$((total_count + 1))
    bin="$out_dir/bin/${src%.rs}"
    log="$out_dir/${src}.log"

    if rustc --edition 2021 -o "$bin" "$src" 2>"$log" && "$bin" >>"$log" 2>&1; then
        result="成功"
        size="$(wc -c <"$bin" | tr -d ' ') bytes"
    else
        result="失敗"
        size="-"
        failed_count=$((failed_count + 1))
    fi

    md_rows+="| \`$src\` | $result | $size |"$'\n'
    md_outputs+=$'\n'"### \`$src\`"$'\n\n''```text'$'\n'"$(cat "$log")"$'\n''```'$'\n'
    html_rows+="<tr class=\"$([[ $result == 成功 ]] && echo ok || echo ng)\"><td><code>$src</code></td><td>$result</td><td>$size</td><td><pre>$(html_escape <"$log")</pre></td></tr>"$'\n'
done

if [[ $failed_count -eq 0 ]]; then
    summary="${total_count}ファイルすべてのビルドと実行に成功しました。"
else
    summary="${total_count}ファイル中${failed_count}ファイルでビルドまたは実行に失敗しました。"
fi

run_link_md=""
run_link_html=""
if [[ -n $run_url ]]; then
    run_link_md="- ワークフローの実行: $run_url"
    run_link_html="<li>ワークフローの実行: <a href=\"$run_url\">$run_url</a></li>"
fi

cat >"$out_dir/rust-build-report.md" <<EOF
# Rustファイルのビルド結果

$summary

- 対象のコミット: \`$head_sha\`
- コンパイラ: \`$rustc_version\`
$run_link_md

| ファイル | 結果 | バイナリのサイズ |
| --- | --- | --- |
${md_rows}
## 実行時の出力
$md_outputs
EOF

cat >"$out_dir/rust-build-report.html" <<EOF
<!doctype html>
<html lang="ja">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Rustファイルのビルド結果</title>
<style>
    :root { color-scheme: light dark; --ok: #1a7f37; --ng: #cf222e; --line: #d0d7de; }
    @media (prefers-color-scheme: dark) { :root { --ok: #3fb950; --ng: #f85149; --line: #30363d; } }
    body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", "Noto Sans JP", sans-serif; margin: 24px; line-height: 1.6; }
    table { border-collapse: collapse; width: 100%; }
    th, td { border: 1px solid var(--line); padding: 6px 10px; text-align: left; vertical-align: top; }
    tr.ok td:nth-child(2) { color: var(--ok); font-weight: 600; }
    tr.ng td:nth-child(2) { color: var(--ng); font-weight: 600; }
    pre { margin: 0; white-space: pre-wrap; }
    button { margin: 12px 0; }
</style>
</head>
<body>
<h1>Rustファイルのビルド結果</h1>
<p>$summary</p>
<ul>
    <li>対象のコミット: <code>$head_sha</code></li>
    <li>コンパイラ: <code>$(html_escape <<<"$rustc_version")</code></li>
    $run_link_html
</ul>
<label><input type="checkbox" id="only-failed"> 失敗したファイルだけを表示する</label>
<table>
    <thead><tr><th>ファイル</th><th>結果</th><th>バイナリのサイズ</th><th>実行時の出力</th></tr></thead>
    <tbody>
$html_rows
    </tbody>
</table>
<script>
    document.getElementById("only-failed").addEventListener("change", (event) => {
        for (const row of document.querySelectorAll("tr.ok")) {
            row.hidden = event.target.checked;
        }
    });
</script>
</body>
</html>
EOF

[[ $failed_count -eq 0 ]]
