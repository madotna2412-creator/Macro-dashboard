#!/usr/bin/env bash
# 매크로 대시보드를 GitHub Pages에 배포하고 검증한다.
# 사용: bash deploy.sh            (push + Pages 활성화 + 검증)
#       bash deploy.sh --verify   (배포 상태 확인만)
set -uo pipefail

OWNER="madotna2412-creator"
REPO="macro-dashboard"
SLUG="$OWNER/$REPO"
URL="https://$OWNER.github.io/$REPO/"
cd "$(dirname "$0")"

step() { printf '\n=== %s ===\n' "$*"; }

if [ "${1:-}" != "--verify" ]; then
  step "1. 저장소 접근 확인"
  if ! gh api "repos/$SLUG" --jq '.full_name + " | " + .visibility' ; then
    echo "저장소에 접근할 수 없습니다. github.com/new 에서 $REPO 저장소(Public, 빈 저장소)를 만들고"
    echo "Pickle GitHub 앱을 해당 저장소(또는 All repositories)에 설치한 뒤 다시 실행하세요."
    exit 1
  fi

  step "2. main 브랜치 푸시"
  git remote remove origin 2>/dev/null
  git remote add origin "https://github.com/$SLUG.git"
  git push -u origin main || { echo "푸시 실패"; exit 1; }

  step "3. GitHub Pages 활성화 (main / 루트)"
  if gh api "repos/$SLUG/pages" >/dev/null 2>&1; then
    echo "이미 Pages가 설정되어 있습니다. 빌드를 다시 트리거합니다."
    gh api -X POST "repos/$SLUG/pages/builds" >/dev/null 2>&1 || true
  else
    gh api -X POST "repos/$SLUG/pages" \
      -f "source[branch]=main" -f "source[path]=/" \
      --jq '.html_url' \
      || { echo "Pages 활성화 실패 (앱에 pages:write 권한이 없을 수 있음)."
           echo "GitHub 저장소 → Settings → Pages → Source: Deploy from a branch → main / (root) 로 직접 설정하세요."
           exit 1; }
  fi
fi

step "4. 빌드 상태 확인"
for i in $(seq 1 20); do
  out=$(gh api "repos/$SLUG/pages/builds/latest" --jq '"\(.status) \(.error.message // "-")"' 2>/dev/null)
  echo "[$i] ${out:-no build yet}"
  case "$out" in built*) break ;; errored*) echo "빌드 오류"; exit 1 ;; esac
  sleep 10
done

step "5. 공개 URL 검증: $URL"
code=$(curl -sS -o /tmp/macro-page.html -w '%{http_code}' "$URL")
echo "HTTP $code / $(wc -c < /tmp/macro-page.html) bytes"
grep -o "<title>[^<]*</title>" /tmp/macro-page.html || true
[ "$code" = "200" ] || { echo "아직 200이 아닙니다. CDN 반영에 몇 분 걸릴 수 있습니다."; exit 1; }
echo "배포 완료: $URL"
