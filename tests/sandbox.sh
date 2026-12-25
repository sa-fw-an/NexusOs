# tests/sandbox.sh: sourced first by every test that deletes, overwrites or installs something. It goes on only in a throwaway container:
# the marker is made by the script that starts the container (tests/arch-container.sh, ubuntu/tests/run-containers.sh), never by hand.
if [ ! -e /run/nexus-test-container ] || { [ ! -e /.dockerenv ] && [ ! -e /run/.containerenv ]; } || [ "$(id -un)" != ada ] || [ "${HOME:-}" != /home/ada ]; then
    echo "This test changes and deletes files in the home folder. It runs only in its own container (see docs/DEVELOPMENT.md). Nothing was done." >&2; exit 99
fi
