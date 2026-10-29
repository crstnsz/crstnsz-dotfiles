coreflags() {
  dotnet cake "$HOME/.dotfiles/tasks/coreflags.cake" --Path="$(realpath "$1")"
}

metadata() {
  dotnet cake "$HOME/.dotfiles/tasks/metadata.cake" --file="$(realpath "$1")"
}