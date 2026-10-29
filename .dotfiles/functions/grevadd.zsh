grevadd() {
  # Verifica se está dentro de um repositório git
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
    echo "Erro: Não é um repositório git."
    return 1
  }

  while true; do
    local -a files types
    local diff_out="$(git diff --name-only 2>/dev/null)"
    if [[ -n "$diff_out" ]]; then
      for file in ${(f)diff_out}; do
        files+=("$file")
        types+=("MODIFICADO")
      done
    fi

    local untracked_out="$(git ls-files --others --exclude-standard 2>/dev/null)"
    if [[ -n "$untracked_out" ]]; then
      for file in ${(f)untracked_out}; do
        files+=("$file")
        types+=("NOVO")
      done
    fi

    local total=${#files[@]}
    if (( total == 0 )); then
      echo "\nNenhum arquivo modificado ou novo para revisar."
      break
    fi

    echo "\n================= Arquivos Pendentes ================="
    local i
    for (( i = 1; i <= total; i++ )); do
      local file="${files[$i]}"
      local type="${types[$i]}"
      if [[ "$type" == "MODIFICADO" ]]; then
        printf "  \033[1;36m[%2d]\033[0m \033[1;33m[%-10s]\033[0m %s\n" "$i" "$type" "$file"
      else
        printf "  \033[1;36m[%2d]\033[0m \033[1;32m[%-10s]\033[0m %s\n" "$i" "$type" "$file"
      fi
    done
    echo "======================================================"
    echo -n "Escolha o número do arquivo para visualizar (ou 'q' para sair): "
    local choice
    read -r choice

    # Sair se digitar q, quit, sair ou enter vazio
    if [[ "$choice" =~ ^[qQsS]$ || "$choice" == "sair" || "$choice" == "quit" || -z "$choice" ]]; then
      break
    fi

    # Validação do número
    if ! [[ "$choice" =~ ^[0-9]+$ ]] || (( choice < 1 || choice > total )); then
      echo "Opção inválida: '$choice'. Tente novamente."
      continue
    fi

    local selected_file="${files[$choice]}"
    local selected_type="${types[$choice]}"

    echo "\n=== [$selected_type] $selected_file ==="
    if [[ "$selected_type" == "MODIFICADO" ]]; then
      local tmpdiff
      tmpdiff=$(mktemp --suffix=.diff 2>/dev/null || mktemp "${TMPDIR:-/tmp}/git-diff.XXXXXX.diff" 2>/dev/null || mktemp)
      git --no-pager diff "$selected_file" > "$tmpdiff"
      hx "$tmpdiff"
      rm -f "$tmpdiff"
    else
      hx "$selected_file"
    fi

    echo -n "Deseja dar git add em '$selected_file'? [s/N] (ou 'p' para pular): "
    local resp
    read -r resp
    if [[ "$resp" =~ ^[sSyY]$ ]]; then
      git add "$selected_file"
      echo "✔ '$selected_file' adicionado!"
    else
      echo "⏭ Pulado."
    fi
  done

  echo "\nRevisão concluída. Status atual:"
  git status -s
}
