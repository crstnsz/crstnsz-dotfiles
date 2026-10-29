 # Lista modificados e novos com preview automático (diff ou bat)
    # [TAB] seleciona múltiplos, [ENTEqaR] faz git add nos selecionados
    grevfzf() {
      local files
      files=$(git status -s | fzf -m --preview '
        file=$(echo {} | awk "{print \$2}")
        if git ls-files --error-unmatch "$file" >/dev/null 2>&1; then
          git diff --color=always "$file"
        else
          bat --color=always --style=numbers "$file"
        fi
      ' | awk '{print $2}')

      if [[ -n "$files" ]]; then
        echo "$files" | xargs -r git add
        echo "Arquivos adicionados com sucesso!"
      fi
    }