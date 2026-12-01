# shellcheck shell=bash
# uname é substituído por uma função para simular outros sistemas.

test_os_name_macos() {
  source "$ROOT/lib/os.sh"
  uname() { printf 'Darwin\n'; }
  assert_eq "$(os::name)" macos
  os::is_macos
  assert_fails os::is_linux
}

test_os_name_linux() {
  source "$ROOT/lib/os.sh"
  uname() { printf 'Linux\n'; }
  assert_eq "$(os::name)" linux
  os::is_linux
  assert_fails os::is_macos
}

test_os_name_unknown() {
  source "$ROOT/lib/os.sh"
  uname() { printf 'FreeBSD\n'; }
  assert_eq "$(os::name)" unknown
}

test_os_arch_normalizes() {
  source "$ROOT/lib/os.sh"
  uname() { printf 'aarch64\n'; }
  assert_eq "$(os::arch)" arm64
  uname() { printf 'amd64\n'; }
  assert_eq "$(os::arch)" x86_64
  uname() { printf 'riscv64\n'; }
  assert_eq "$(os::arch)" riscv64
}

test_os_distro_reads_os_release() {
  source "$ROOT/lib/os.sh"
  uname() { printf 'Linux\n'; }
  local fixture
  fixture="$(mktemp)"
  printf 'NAME="Ubuntu"\nID="ubuntu"\nID_LIKE=debian\n' >"$fixture"
  assert_eq "$(SHKIT_OS_RELEASE="$fixture" os::distro)" ubuntu
  rm -f "$fixture"
}

test_os_distro_missing_file() {
  source "$ROOT/lib/os.sh"
  uname() { printf 'Linux\n'; }
  assert_eq "$(SHKIT_OS_RELEASE=/nao/existe os::distro)" unknown
}

test_os_distro_macos() {
  source "$ROOT/lib/os.sh"
  uname() { printf 'Darwin\n'; }
  assert_eq "$(os::distro)" macos
}
