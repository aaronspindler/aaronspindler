#!/usr/bin/env bash
set -euo pipefail

readme_path="${README_PATH:-README.md}"
posts_url="${BLOG_POSTS_URL:-https://aaronspindler.com/api/posts/}"
posts_file="${BLOG_POSTS_FILE:-}"

if [[ ! -f "$readme_path" ]]; then
  echo "README not found: $readme_path" >&2
  exit 1
fi

start_count=$(grep -c '^<!-- BLOG_START -->$' "$readme_path" || true)
end_count=$(grep -c '^<!-- BLOG_END -->$' "$readme_path" || true)

if [[ "$start_count" != "1" || "$end_count" != "1" ]]; then
  echo "Expected exactly one BLOG_START and one BLOG_END marker in $readme_path" >&2
  exit 1
fi

start_line=$(grep -n '^<!-- BLOG_START -->$' "$readme_path" | cut -d: -f1)
end_line=$(grep -n '^<!-- BLOG_END -->$' "$readme_path" | cut -d: -f1)

if (( start_line >= end_line )); then
  echo "BLOG_START marker must appear before BLOG_END marker in $readme_path" >&2
  exit 1
fi

if [[ -n "$posts_file" ]]; then
  posts=$(cat "$posts_file")
else
  posts=$(curl -fsSL "$posts_url")
fi

if [[ "$(jq -r '.status // empty' <<<"$posts")" != "success" ]]; then
  echo "Blog API request did not return success" >&2
  exit 1
fi

post_count=$(jq '.data.posts | length' <<<"$posts")

if (( post_count == 0 )); then
  echo "Blog API returned no posts" >&2
  exit 1
fi

content_file=$(mktemp)
updated_readme=$(mktemp)
trap 'rm -f "$content_file" "$updated_readme"' EXIT

{
  echo "> **Latest posts from [aaronspindler.com](https://aaronspindler.com)**  "
  echo ">"
  jq -r '.data.posts[] | "> • [\(.title)](\(.url))  "' <<<"$posts"
} > "$content_file"

awk -v content_file="$content_file" '
  $0 == "<!-- BLOG_START -->" {
    print
    while ((getline line < content_file) > 0) {
      print line
    }
    in_blog_block = 1
    next
  }
  $0 == "<!-- BLOG_END -->" {
    in_blog_block = 0
    print
    next
  }
  !in_blog_block {
    print
  }
' "$readme_path" > "$updated_readme"

mv "$updated_readme" "$readme_path"
