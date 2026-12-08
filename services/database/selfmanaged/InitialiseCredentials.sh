

# Self-managed database strategy: generate randomized alphanumeric credentials via OpenSSL
DB_NAME="n$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-8 | "${TR}" '[:upper:]' '[:lower:]')n"
DB_PASSWORD="p$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-8 | "${TR}" '[:upper:]' '[:lower:]')p"
DB_USERNAME="u$(${OPENSSL} rand -base64 32 | ${TR} -cd 'a-zA-Z0-9' | "${CUT}" -b 1-8 | "${TR}" '[:upper:]' '[:lower:]')u"
DB_IDENTIFIER="self-managed"

# Persist final resolved database parameters into the global toolkit configuration
"${set_variable_value_script}" "DB_NAME=${DB_NAME}"
"${set_variable_value_script}" "DB_PASSWORD=${DB_PASSWORD}"
"${set_variable_value_script}" "DB_USERNAME=${DB_USERNAME}"
"${set_variable_value_script}" "DB_PORT=${DB_PORT}"
"${set_variable_value_script}" "DB_IDENTIFIER=${DB_IDENTIFIER}"
