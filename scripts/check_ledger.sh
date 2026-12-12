#!/usr/bin/env bash

failures=0

check_structure() {
  local dir
  for dir in batches scripts tests/sample_batches; do
    if [[ ! -d "$dir" ]]; then
      echo "[FAIL] Missing required directory: $dir" >&2
      (( failures++ ))
    fi
  done

  if [[ ! -f "tests/expected_output.txt" ]]; then
    echo "[FAIL] Missing required file: tests/expected_output.txt" >&2
    (( failures++ ))
  fi
}

check_scripts() {
  local script first_line
  shopt -s nullglob
  local scripts=(scripts/*.sh)
  shopt -u nullglob

  if (( ${#scripts[@]} == 0 )); then
    echo "[FAIL] No .sh scripts found in scripts/" >&2
    (( failures++ ))
    return
  fi

  for script in "${scripts[@]}"; do
    first_line=$(head -n 1 "$script")
    first_line="${first_line//$'\r'/}"

    if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
      echo "[FAIL] Invalid shebang in $script: $first_line" >&2
      (( failures++ ))
    fi

    if [[ ! -x "$script" ]]; then
      echo "[FAIL] Script is not executable: $script" >&2
      (( failures++ ))
    fi

    if ! bash -n "$script"; then
      echo "[FAIL] Syntax error in $script" >&2
      (( failures++ ))
    fi
  done
}

check_secrets() {
  local matches
  matches=$(grep -rnE --exclude="check_ledger.sh" "(CARD_NUMBER=|CVV=|SECRET_KEY=)" batches/ scripts/ 2>/dev/null)

  if [[ -n "$matches" ]]; then
    echo "[FAIL] Potential secret(s) detected:" >&2
    echo "$matches" >&2
    (( failures++ ))
  fi
}

check_batches() {
  local filepath line_num tx_id category status amount extra
  shopt -s nullglob
  local csv_files=(batches/*.csv)
  shopt -u nullglob

  if (( ${#csv_files[@]} == 0 )); then
    echo "[FAIL] No .csv files found in batches/" >&2
    (( failures++ ))
    return
  fi

  for filepath in "${csv_files[@]}"; do
    if [[ ! -s "$filepath" ]]; then
      echo "[FAIL] CSV file is empty: $filepath" >&2
      (( failures++ ))
      continue
    fi

    line_num=0
    while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id" ]]; do
      (( line_num++ ))
      amount="${amount//$'\r'/}"
      extra="${extra//$'\r'/}"

      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        echo "[FAIL] $filepath (line $line_num): Must have exactly 4 columns with non-empty tx_id and category." >&2
        (( failures++ ))
      fi

      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] $filepath (line $line_num): Invalid status '$status'." >&2
        (( failures++ ))
      fi

      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] $filepath (line $line_num): Invalid amount '$amount'." >&2
        (( failures++ ))
      fi
    done < "$filepath"
  done
}

check_functional_test() {
  if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    echo "[FAIL] Functional test output does not match tests/expected_output.txt" >&2
    (( failures++ ))
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi