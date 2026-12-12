repository=daehyunpy/my-nix-config
origin=https://github.com/$repository.git

ci_passed() {
  local sha=$1
  curl --fail --silent --show-error --max-time 20 \
    --header 'Accept: application/vnd.github+json' \
    "https://api.github.com/repos/$repository/actions/workflows/validate.yml/runs?branch=main&event=push&head_sha=$sha&per_page=1" |
    jq -e --arg sha "$sha" --arg repo "$repository" '
      .workflow_runs[0] |
      .head_sha == $sha and .head_repository.full_name == $repo and
      .head_branch == "main" and .event == "push" and
      .status == "completed" and .conclusion == "success"
    ' >/dev/null
}
