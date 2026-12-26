function fxGetCpuArch()
{
  case "$(uname -m)" in
    x86_64) echo "amd64";;
    aarch64 | arm64) echo "arm64";;
  esac
}


##
## nginx.org builds its packages for Ubuntu 26.04 for x86-64-v3 CPUs (AVX2, ...). On an older CPU, apt installs them
## without any error, but nginx never starts: "CPU ISA level is lower than required".
## Its packages for the previous Ubuntu releases run on any CPU. The levels don't exist on other architectures
##
function fxRequireNginxCompatibleCpu()
{
  fxTitle "Checking CPU compatibility with nginx..."

  if [ "$(fxGetCpuArch)" != "amd64" ] || fxVersionMinCheck 26.04 "$(fxGetUbuntuVersion)"; then
    fxOK "OK, no specific CPU required on this system"
    return 0
  fi

  ## it's the system loader which refuses to start nginx: ask it directly
  if /lib64/ld-linux-x86-64.so.2 --help | grep -q 'x86-64-v3 (supported'; then
    fxOK "OK, your CPU supports x86-64-v3"
    return 0
  fi

  fxCatastrophicError "The nginx.org packages require an x86-64-v3 CPU, and this one doesn't support it: nginx would never start"
}
