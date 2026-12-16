# GitHub에서 Claude · ChatGPT · Gemini 같이 쓰기

저장소의 `.github/workflows/` 폴더에 아래 3개 파일을 넣으면, 이슈나 PR 댓글에서 AI를 불러 쓸 수 있어요.

| 댓글에 쓰는 말 | 누가 답하나 | 하는 일 | 필요한 Secret |
|---|---|---|---|
| `@claude` | Claude | 답변 + 코드 수정·커밋까지 | `ANTHROPIC_API_KEY` 또는 `CLAUDE_CODE_OAUTH_TOKEN` |
| `@gpt` | ChatGPT (OpenAI Codex) | 코드를 읽고 댓글로 답변·리뷰 | `OPENAI_API_KEY` |
| `@gemini` | Gemini | 코드를 읽고 댓글로 답변·리뷰 | `GEMINI_API_KEY` |

예: PR에서 `@claude 플레이어 달리기 속도 1.2배로 올려줘` → Claude가 커밋,
이어서 `@gpt 이 변경 리뷰해줘`, `@gemini 버그 가능성 봐줘` → 각자 댓글로 의견.

## 직접 하셔야 하는 일

### 1. 키 발급
- **Claude**: 두 가지 중 하나
  - Claude Pro/Max 구독이 있으면: 터미널에서 `claude setup-token` 실행 → 나온 토큰을 `CLAUDE_CODE_OAUTH_TOKEN`으로 등록 (추가 비용 없음)
  - 아니면 https://console.anthropic.com 에서 API 키 발급 → `ANTHROPIC_API_KEY`
- **ChatGPT**: https://platform.openai.com/api-keys 에서 키 발급 → `OPENAI_API_KEY` (ChatGPT 구독과 별개로 API 사용량 과금)
- **Gemini**: https://aistudio.google.com/apikey 에서 키 발급 → `GEMINI_API_KEY` (무료 한도 있음)

### 2. 저장소에 Secret 등록
저장소 → **Settings → Secrets and variables → Actions → New repository secret** 에서 위 이름 그대로 등록.

### 3. Claude GitHub 앱 설치
https://github.com/apps/claude 에서 이 저장소에 설치. (`@claude`가 댓글을 쓰고 커밋하려면 필요)

## 참고
- `@gpt`, `@gemini`는 저장소 주인/협업자가 쓴 댓글에만 반응해요 (남이 키를 쓰는 걸 막기 위해).
- `@codex`는 ChatGPT의 Codex 앱(chatgpt.com/codex)이 쓰는 이름이라 겹치지 않게 `@gpt`로 했어요. Codex 앱을 따로 연결하면 `@codex review`도 쓸 수 있어요.
- 사용한 Action: `anthropics/claude-code-action@v1`, `openai/codex-action@v1`, `google-github-actions/run-gemini-cli@v0`
