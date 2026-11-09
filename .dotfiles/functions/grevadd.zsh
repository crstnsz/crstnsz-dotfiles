grevadd() {
  # Verifica se está dentro de um repositório git
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
    echo "Erro: Não é um repositório git."
    return 1
  }

  local -a files types
  local diff_out untracked_out total i file type choice resp sel
  local current_idx selected_file selected_type show_diff

  # Função auxiliar para recarregar lista de arquivos pendentes
  _grevadd_load_files() {
    files=()
    types=()

    diff_out="$(git diff --name-only 2>/dev/null)"
    if [[ -n "$diff_out" ]]; then
      for file in ${(f)diff_out}; do
        files+=("$file")
        types+=("MODIFICADO")
      done
    fi

    untracked_out="$(git ls-files --others --exclude-standard 2>/dev/null)"
    if [[ -n "$untracked_out" ]]; then
      for file in ${(f)untracked_out}; do
        files+=("$file")
        types+=("NOVO")
      done
    fi

    total=${#files[@]}
  }

  # Função auxiliar para exibir o diff ou arquivo diretamente no terminal usando git diff
  _grevadd_show_file() {
    local f="$1"
    local t="$2"

    echo "\n=== [$t] $f ==="
    if [[ "$t" == "MODIFICADO" ]]; then
      git --no-pager diff "$f"
    else
      if command -v bat >/dev/null 2>&1; then
        bat --style=numbers --paging=never "$f"
      else
        cat "$f"
      fi
    fi
  }

  # Função auxiliar para listar os arquivos e escolher qual revisar/editar
  _grevadd_list_and_select() {
    _grevadd_load_files
    if (( total == 0 )); then
      echo "\nNenhum arquivo pendente para listar."
      return 1
    fi

    echo "\n================= Arquivos Pendentes ================="
    for (( i = 1; i <= total; i++ )); do
      local f="${files[$i]}"
      local t="${types[$i]}"
      if [[ "$t" == "MODIFICADO" ]]; then
        printf "  \033[1;36m[%2d]\033[0m \033[1;33m[%-10s]\033[0m %s\n" "$i" "$t" "$f"
      else
        printf "  \033[1;36m[%2d]\033[0m \033[1;32m[%-10s]\033[0m %s\n" "$i" "$t" "$f"
      fi
    done
    echo "======================================================"
    echo -n "Escolha o número do arquivo (ou Enter para voltar): "
    read -r sel

    if [[ -n "$sel" ]]; then
      if [[ "$sel" =~ ^[0-9]+$ ]] && (( sel >= 1 && sel <= total )); then
        current_idx=$sel
        show_diff=true
        return 0
      else
        echo "Opção inválida: '$sel'."
      fi
    fi
    return 1
  }

  {
    _grevadd_load_files

    if (( total == 0 )); then
      echo "\nNenhum arquivo modificado ou novo para revisar."
      return 0
    fi

    current_idx=1
    show_diff=true

    while true; do
      # Se todos os arquivos foram adicionados/resolvidos
      if (( total == 0 )); then
        echo "\n✔ Todos os arquivos foram revisados e adicionados!"
        break
      fi

      # Se o índice ultrapassou o final da lista atual
      if (( current_idx > total )); then
        echo "\n======================================================"
        echo "Fim da lista alcançado ($total arquivo(s) ainda pendente(s))."
        echo "  \033[1;32m[R]\033[0m Reiniciar do primeiro arquivo pendente"
        echo "  \033[1;36m[L]\033[0m Listar arquivos para escolher"
        echo "  \033[1;31m[S]\033[0m Sair"
        echo "======================================================"
        echo -n "Opção [R/l/s]: "
        read -r resp
        if [[ "$resp" =~ ^[sSqQ]$ || "$resp" == "sair" || "$resp" == "quit" ]]; then
          break
        elif [[ "$resp" =~ ^[lL]$ ]]; then
          _grevadd_list_and_select
          continue
        else
          current_idx=1
          show_diff=true
          continue
        fi
      fi

      selected_file="${files[$current_idx]}"
      selected_type="${types[$current_idx]}"

      # Exibe o diff ou arquivo diretamente no terminal
      if [[ "$show_diff" == true ]]; then
        _grevadd_show_file "$selected_file" "$selected_type"
        show_diff=false
      fi

      # Menu de opções para o arquivo corrente
      echo "\n------------------------------------------------------"
      echo "Arquivo [$current_idx/$total]: \033[1;33m$selected_file\033[0m ($selected_type)"
      echo "  \033[1;32m[A]\033[0m Git add e próximo"
      echo "  \033[1;34m[P]\033[0m Próximo (ignorar/pular)"
      echo "  \033[1;36m[L]\033[0m Listar arquivos para escolher"
      echo "  \033[1;35m[E]\033[0m Editar arquivo no editor"
      echo "  \033[1;31m[S]\033[0m Sair"
      echo "------------------------------------------------------"
      echo -n "Opção [A/p/l/e/s]: "
      read -r choice

      if [[ "$choice" =~ ^[aA]$ ]]; then
        git add "$selected_file"
        echo "✔ '$selected_file' adicionado!"
        _grevadd_load_files
        # Ao adicionar, o item sai da lista e o próximo passa a ocupar current_idx
        show_diff=true
      elif [[ "$choice" =~ ^[pP]$ ]]; then
        echo "⏭ Pulado: '$selected_file'"
        (( current_idx++ ))
        show_diff=true
      elif [[ "$choice" =~ ^[lL]$ ]]; then
        _grevadd_list_and_select
      elif [[ "$choice" =~ ^[eE]$ ]]; then
        hx "$selected_file"
        _grevadd_load_files
        show_diff=true
      elif [[ "$choice" =~ ^[sSqQ]$ || "$choice" == "sair" || "$choice" == "quit" ]]; then
        break
      else
        echo "Opção inválida: '$choice'. Digite A, P, L, E ou S."
        show_diff=false
      fi
    done

    echo "\nRevisão concluída. Status atual:"
    git status -s
  } always {
    unfunction _grevadd_load_files _grevadd_show_file _grevadd_list_and_select 2>/dev/null
  }
}
