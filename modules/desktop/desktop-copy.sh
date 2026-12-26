notify() { notify-send -a Clipboard -t 2000 "$1"; }

# Finish the selection before taking ownership of the clipboard.
case ${1:-} in
  colour)
    picked=$(niri msg pick-color)
    [[ $picked =~ \#[[:xdigit:]]{6} ]] || exit 0
    value=${BASH_REMATCH[0]}
    message="Copied $value"
    ;;
  text)
    region=$(slurp) || exit 0
    # Keep the screenshot in the pipe, out of Pictures and clipboard history.
    # A single OCR thread is faster for short selections.
    if ! value=$(grim -g "$region" - |
      OMP_THREAD_LIMIT=1 tesseract stdin stdout -l eng --psm 6 --dpi 300); then
      notify "Text capture failed"
      exit 1
    fi
    if [[ $value != *[![:space:]]* ]]; then
      notify "No text found in the selection"
      exit 0
    fi
    message="Text copied"
    ;;
  *)
    echo "Usage: desktop-copy colour|text" >&2
    exit 2
    ;;
esac

printf '%s' "$value" | wl-copy --type 'text/plain;charset=utf-8'
notify "$message"
