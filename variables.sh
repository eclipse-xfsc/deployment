#!/usr/bin/env bash

PROFILE=""
DOMAIN=""
EMAIL=""
DNSTOKEN=""
TENANT=""

DISABLE_EXTERNAL_DNS=false
DISABLE_CERT_MANAGER=false
INSTALL_OCM_WSTACK=false

usage() {
  echo "Usage: $0 --profile <profile> --domain <domain> --email <email> --tenant <tenant> [--dnstoken <token>] [--disable-external-dns] [--disable-cert-manager] [--install-ocm-wstack]"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile|--domain|--email|--dnstoken|--tenant)
      if [[ $# -lt 2 || -z "$2" || "$2" == --* ]]; then
        echo "Fehlender Wert für $1" >&2
        usage
        exit 1
      fi

      case "$1" in
        --profile)  PROFILE="$2" ;;
        --domain)   DOMAIN="$2" ;;
        --email)    EMAIL="$2" ;;
        --dnstoken) DNSTOKEN="$2" ;;
        --tenant)   TENANT="$2" ;;
      esac
      shift 2
      ;;

    --disable-external-dns)
      DISABLE_EXTERNAL_DNS=true
      shift
      ;;

    --disable-cert-manager)
      DISABLE_CERT_MANAGER=true
      shift
      ;;

    --install-ocm-wstack)
      INSTALL_OCM_WSTACK=true
      shift
      ;;

    -h|--help)
      usage
      exit 0
      ;;

    *)
      echo "Unknown parameter: $1" >&2
      usage
      exit 1
      ;;
  esac
done

# Validate mandatory parameters
if [[ -z "$PROFILE" || -z "$DOMAIN" || -z "$TENANT" ]]; then
  usage
  exit 1
fi

# Email is required if cert-manager is enabled
if [[ "$DISABLE_CERT_MANAGER" == "false" && -z "$EMAIL" ]]; then
  echo "Fehler: --email ist erforderlich, wenn cert-manager aktiviert ist." >&2
  usage
  exit 1
fi

# DNS token is required if external-dns is enabled
if [[ "$DISABLE_EXTERNAL_DNS" == "false" && -z "$DNSTOKEN" ]]; then
  echo "Fehler: --dnstoken ist erforderlich, wenn External DNS aktiviert ist." >&2
  usage
  exit 1
fi

export PROFILE DOMAIN EMAIL DNSTOKEN TENANT
export DISABLE_EXTERNAL_DNS DISABLE_CERT_MANAGER INSTALL_OCM_WSTACK