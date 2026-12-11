grevadd() {
  # Verifica se está dentro de um repositório git
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
    echo "Erro: Não é um repositório git."
    return 1
  }

  local repo_root
  repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || return 1

  local -a files types
  local total i file choice resp sel confirm
  local current_idx selected_file selected_type show_diff

  # Função auxiliar para recarregar lista de arquivos pendentes
  _grevadd_load_files() {
    files=()
    types=()

    local diff_out="$(git -C "$repo_root" diff --name-status 2>/dev/null)"
    if [[ -n "$diff_out" ]]; then
      local line
      for line in ${(f)diff_out}; do
        local parts=("${(@ps:\t:)line}")
        local st="${parts[1]}"
        local f="${parts[2]}"

        # Se for renomeado (ex: R100), o destino é o 3º elemento
        if [[ "$st" =~ ^R ]] && (( ${#parts[@]} >= 3 )); then
          f="${parts[3]}"
        fi

        [[ -z "$f" ]] && continue

        if [[ "$st" =~ ^D ]]; then
          files+=("$f")
          types+=("DELETADO")
        else
          files+=("$f")
          types+=("MODIFICADO")
        fi
      done
    fi

    local untracked_out="$(git -C "$repo_root" ls-files --others --exclude-standard 2>/dev/null)"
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
    local full_path="$repo_root/$f"

    echo "\n=== [$t] $f ==="
    if [[ "$t" == "MODIFICADO" || "$t" == "DELETADO" ]]; then
      # O '--' é essencial para evitar erro caso o arquivo tenha sido deletado
      git -C "$repo_root" --no-pager diff -- "$f"
    else
      if [[ -f "$full_path" ]]; then
        if command -v bat >/dev/null 2>&1; then
          bat --style=numbers --paging=never "$full_path"
        else
          cat "$full_path"
        fi
      else
        echo "(Arquivo não encontrado no disco)"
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
      elif [[ "$t" == "DELETADO" ]]; then
        printf "  \033[1;36m[%2d]\033[0m \033[1;31m[%-10s]\033[0m %s\n" "$i" "$t" "$f"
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
      echo "\nNenhum arquivo modificado, deletado ou novo para revisar."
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

      # Cor do tipo de arquivo para o menu
      local type_color="\033[1;33m"
      if [[ "$selected_type" == "DELETADO" ]]; then
        type_color="\033[1;31m"
      elif [[ "$selected_type" == "NOVO" ]]; then
        type_color="\033[1;32m"
      fi

      # Menu de opções para o arquivo corrente
      echo "\n------------------------------------------------------"
      echo "Arquivo [$current_idx/$total]: \033[1;33m$selected_file\033[0m (${type_color}${selected_type}\033[0m)"
      echo "  \033[1;32m[A]\033[0m Git add e próximo"
      echo "  \033[1;34m[P]\033[0m Próximo (ignorar/pular)"
      echo "  \033[1;36m[L]\033[0m Listar arquivos para escolher"
      if [[ "$selected_type" != "DELETADO" ]]; then
        echo "  \033[1;35m[E]\033[0m Editar arquivo no editor"
      fi
      if [[ "$selected_type" != "NOVO" ]]; then
        echo "  \033[1;31m[D]\033[0m Desfazer alterações (git restore)"
      fi
      echo "  \033[1;31m[S]\033[0m Sair"
      echo "------------------------------------------------------"
      echo -n "Opção [a/p/l/e/d/s]: "
      read -r choice

      if [[ "$choice" =~ ^[aA]$ ]]; then
        git -C "$repo_root" add -- "$selected_file"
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
        if [[ "$selected_type" == "DELETADO" || ! -e "$repo_root/$selected_file" ]]; then
          echo "\n⚠️  O arquivo foi deletado e não pode ser aberto para edição."
          show_diff=false
        else
          hx "$repo_root/$selected_file"
          _grevadd_load_files
          show_diff=true
        fi
      elif [[ "$choice" =~ ^[dD]$ || "$choice" == "desfazer" ]]; then
        if [[ "$selected_type" == "NOVO" ]]; then
          echo "\n⚠️  O arquivo é novo (não rastreado) e não pode ser restaurado com git restore."
          show_diff=false
        else
          echo -n "Tem certeza que deseja desfazer as alterações em '$selected_file'? [s/N]: "
          read -r confirm
          if [[ "$confirm" =~ ^[sSyY]$ || "$confirm" =~ ^(sim|yes)$ ]]; then
            if git -C "$repo_root" restore -- "$selected_file"; then
              echo "✔ Alterações desfeitas em '$selected_file'!"
              _grevadd_load_files
              show_diff=true
            else
              echo "❌ Erro ao executar git restore em '$selected_file'."
              show_diff=false
            fi
          else
            echo "Operação cancelada."
            show_diff=false
          fi
        fi
      elif [[ "$choice" =~ ^[sSqQ]$ || "$choice" == "sair" || "$choice" == "quit" ]]; then
        break
      else
        echo "Opção inválida: '$choice'. Digite A, P, L, E, D ou S."
        show_diff=false
      fi
    done

    echo "\nRevisão concluída. Status atual:"
    git -C "$repo_root" status -s
  } always {
    unfunction _grevadd_load_files _grevadd_show_file _grevadd_list_and_select 2>/dev/null
  }
}
