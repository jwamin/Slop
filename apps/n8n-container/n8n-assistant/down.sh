#!/bin/sh
# Stop the stack. Add --rm to also delete the containers (volumes are kept).
for c in n8n-assistant-runners n8n-assistant searxng sandbox-runner-1 sandbox-api; do
	container stop "$c" >/dev/null 2>&1 && echo "stopped $c"
	[ "${1:-}" = "--rm" ] && container rm "$c" >/dev/null 2>&1 && echo "removed $c"
done
exit 0
