#!/bin/bash

# ===================================================================
# Script:         Panel de Renovaciones LisaServer (Todo en Uno)
# Autor:          LisaServer.com
# Versión:        10.4 (Consola Pura y Corrección de Errores)
# Fecha:          15/08/2025
# Desc:           Eliminado el uso de 'dialog'. Toda la interacción ahora es en la consola. Corregido error en la función de eliminar.
# ===================================================================

# --- HISTORIAL DE VERSIONES (CHANGELOG) ---
# v10.4 (15/08/2025): Eliminado 'dialog' de las funciones de añadir/eliminar. Corregido bug en la lógica de eliminación.
# v10.3 (15/08/2025): Implementado un bucle con 'sleep' calculado para que el proceso se autogestione y ejecute a una hora fija diaria.
# v10.2 (15/08/2025): Reemplazado el demonio de bucle/sleep con una gestión de cron integrada.
# v10.1 (15/08/2025): Añadida función para programar la hora exacta de ejecución diaria.
# v10.0 (15/08/2025): Establecida como nueva versión base.
# ------------------------------------------

# --- CONFIGURACIÓN GENERAL ---
VERSION="10.4"
DIAS_DE_AVISO="10 5 3 1 0"
# --- CONFIGURACIÓN POR DEFECTO DE TELEGRAM ---
TELEGRAM_BOT_TOKEN="7301429582:AAE-9-JpNpM1z7DoB7PcLqMLedi7vXoQO08" # Token del Bot de Telegram
TELEGRAM_CHAT_ID="-1002348233546" # ID del chat por defecto
SUPERGRUPO_ID=""                # ID del hilo por defecto (si lo hay)
# --- CONFIGURACIÓN DE RESUMEN DIARIO ---
RESUMEN_CHAT_ID="-1002348233546"
RESUMEN_HILO_ID="606"

# --- DEFINICIÓN DE COLORES ---
ROJO="\e[31m"
VERDE="\e[32m"
AMARILLO="\e[33m"
CYAN="\e[36m"
AZUL_CLARO="\e[94m"
MAGENTA="\e[35m"
GRIS="\e[90m"
BLANCO_BRILLANTE="\e[97m"
FIN="\e[0m"

# --- FUNCIÓN DE DEPENDENCIAS ---
check_and_install_dependencies() {
    local pkgs_to_install=""
    local required_pkgs="nano bc curl jq dialog"
    for pkg in $required_pkgs; do
        if ! command -v $pkg >/dev/null 2>&1; then
            pkgs_to_install="$pkgs_to_install $pkg"
        fi
    done
    if [ -n "$pkgs_to_install" ]; then
        echo -e "${AMARILLO}Algunos paquetes necesarios no están instalados: ($pkgs_to_install ).${FIN}"
        printf "› ¿Quieres intentar instalarlos ahora? (s/n): "
        read -r user_consent
        if [ "$user_consent" != "s" ] && [ "$user_consent" != "S" ]; then
            echo -e "${ROJO}Instalación cancelada.${FIN}"; exit 1
        fi
        local install_cmd=""
        if command -v apt-get >/dev/null 2>&1; then install_cmd="sudo apt-get install -y"
        elif command -v dnf >/dev/null 2>&1; then install_cmd="sudo dnf install -y"
        elif command -v yum >/dev/null 2>&1; then install_cmd="sudo yum install -y"
        elif command -v pacman >/dev/null 2>&1; then install_cmd="sudo pacman -S --noconfirm"
        else echo -e "${ROJO}No se pudo detectar un gestor de paquetes. Instala ($pkgs_to_install) manualmente.${FIN}"; exit 1
        fi
        echo "Instalando dependencias..."; $install_cmd $pkgs_to_install
    fi
}

# --- FUNCIONES DE EXTRACCIÓN DE DATOS ---
_get_data_only_block() { awk '/^# --- INICIO DE DATOS ---/,/^# --- FIN DE DATOS ---/' "$0" | grep -v '^#'; }
_get_full_edit_block() { awk '/^# === INSTRUCCIONES PARA EDITAR DATOS DE RENOVACIONES/,/^# --- FIN DE DATOS ---/' "$0"; }
_get_planes_pago_block() { awk '/^# --- INICIO DE PLANES DE PAGO ---/,/^# --- FIN DE PLANES DE PAGO ---/' "$0" | grep -v '^#'; }
_get_full_planes_pago_edit_block() { awk '/^# === INSTRUCCIONES PARA EDITAR PLANES DE PAGO/,/^# --- FIN DE PLANES DE PAGO ---/' "$0"; }

# --- FUNCIÓN PARA OBTENER CAMBIO EUR -> USD EN TIEMPO REAL---
_get_eur_usd_rate() {
    local rate=$(curl -s 'https://open.er-api.com/v6/latest/EUR' | jq -r '.rates.USD')
    if [[ "$rate" =~ ^[0-9.]+$ ]] && [ "$rate" != "null" ]; then
        echo "$rate"
    else
        echo ""
    fi
}

# --- FUNCIÓN PARA OBTENER DATOS DE UN PLAN DE PAGO ---
_get_plan_details() {
    local plan_id="$1"
    _get_planes_pago_block | grep "^${plan_id} " | awk '{print $2 " " $3}'
}

# --- FUNCIÓN PARA AÑADIR NUEVA RENOVACIÓN ---
anadir_renovacion() {
    clear
    echo -e "${BLANCO_BRILLANTE}--- Añadir Nueva Renovación ---${FIN}"
    
    local plans_array=()
    local i=1
    echo -e "\n${CYAN}Planes de Pago Disponibles:${FIN}"
    while IFS= read -r line; do
        if [ -z "$line" ]; then continue; fi
        local id=$(echo "$line" | awk '{print $1}')
        local amount=$(echo "$line" | awk '{print $2}')
        local desc=$(echo "$line" | awk '{print $4}')
        printf "  ${AMARILLO}%2d) ${BLANCO_BRILLANTE}(%s€) ${GRIS}- ${desc//_/ }${FIN}\n" "$i" "$amount"
        plans_array+=("$id")
        i=$((i+1))
    done < <(_get_planes_pago_block | sort -k2n)

    if [ ${#plans_array[@]} -eq 0 ]; then
        echo -e "\n${ROJO}No se han definido Planes de Pago. Añádelos primero desde el menú.${FIN}"; sleep 3; return
    fi
    
    local choice
    while true; do
        printf "\n› Elige un plan (1-${#plans_array[@]}): "
        read choice
        if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le ${#plans_array[@]} ]; then
            break
        else
            echo -e "${ROJO}Opción no válida. Inténtalo de nuevo.${FIN}"
        fi
    done
    
    local PLAN_ID=${plans_array[$((choice-1))]}
    clear
    echo -e "${BLANCO_BRILLANTE}--- Añadir Nueva Renovación ---${FIN}"
    echo -e "${CYAN}Plan de Pago seleccionado: ${PLAN_ID}${FIN}"

    printf "\nNombre del Cliente: "; read CLIENTE
    printf "Referencia: "; read REFERENCIA
    printf "Ref. Servidor: "; read REF_SERVIDOR
    printf "IP del Servidor: "; read IP
    printf "Día de Renovación (1-31): "; read DIA
    printf "Pagado (S/N): "; read ESTADO
    echo -e "${GRIS}--- Opcional ---${FIN}"
    printf "Día de Notificación Agrupada (dejar en blanco si no aplica): "; read DIA_AGRUPADO
    printf "ID del Chat de Telegram (dejar en blanco si no aplica): "; read CHAT_ID_CLIENTE
    printf "ID del Hilo de Telegram (dejar en blanco si no aplica): "; read THREAD_ID_CLIENTE
    printf "Nombre del Hilo (opcional, sin espacios): "; read THREAD_NAME

    if [ -z "$CLIENTE" ] || [ -z "$REFERENCIA" ] || [ -z "$IP" ] || [ -z "$DIA" ] || [ -z "$ESTADO" ]; then
        echo -e "\n${ROJO}Error: Todos los campos principales son obligatorios. Operación cancelada.${FIN}"; sleep 2; return
    fi
    
    NUEVA_FILA_FORMATEADA=$(printf "%-20s %-15s %-8s %-17s %-5s %-8s %-6s %-18s %-6s %-20s %s" \
        "$CLIENTE" "$REFERENCIA" "${REF_SERVIDOR:-L04}" "$IP" "$DIA" "$PLAN_ID" "$ESTADO" \
        "${CHAT_ID_CLIENTE:--}" "${THREAD_ID_CLIENTE:--}" "${THREAD_NAME:--}" "${DIA_AGRUPADO:--}")

    sed -i "/^# --- FIN DE DATOS ---/i\\$NUEVA_FILA_FORMATEADA" "$0"
    chmod +x "$0"
    echo -e "\n${VERDE}✅ ¡Éxito! Renovación añadida.${FIN}"
    echo -e "${AMARILLO}AVISO: Reinicia el proceso automático para aplicar los cambios.${FIN}"; sleep 4
    exec "$0" "$@"
}

# --- FUNCIÓN PARA ELIMINAR RENOVACIÓN ---
eliminar_renovacion() {
    clear
    echo -e "${BLANCO_BRILLANTE}--- Eliminar Renovación ---${FIN}"

    local lines_array=()
    local i=1
    while IFS= read -r line; do
        if [ -z "$line" ]; then continue; fi
        local display_text=$(echo "$line" | awk '{printf "%-20s %-15s %-17s", $1, $2, $4}')
        printf "  ${AMARILLO}%2d) ${CYAN}%s${FIN}\n" "$i" "$display_text"
        lines_array+=("$line")
        i=$((i+1))
    done < <(_get_data_only_block)
    
    if [ ${#lines_array[@]} -eq 0 ]; then
        echo -e "\n${AMARILLO}No hay renovaciones para eliminar.${FIN}"; sleep 3; return
    fi

    local choice
    while true; do
        printf "\n› Elige una renovación para ELIMINAR (0 para cancelar): "
        read choice
        if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 0 ] && [ "$choice" -le ${#lines_array[@]} ]; then
            break
        else
            echo -e "${ROJO}Opción no válida. Inténtalo de nuevo.${FIN}"
        fi
    done

    if [ "$choice" -eq 0 ]; then
        echo -e "\n${AMARILLO}Operación cancelada.${FIN}"; sleep 2; return
    fi

    local line_to_delete="${lines_array[$((choice-1))]}"
    printf "\n¿Estás seguro de que quieres eliminar esta renovación?\n${GRIS}› %s${FIN}\n" "$line_to_delete"
    printf "Esta acción no se puede deshacer. (s/n): "
    read confirm
    
    if [[ "$confirm" != "s" ]] && [[ "$confirm" != "S" ]]; then
        echo -e "\n${AMARILLO}Eliminación cancelada.${FIN}"; sleep 2; return
    fi

    local TMP_FILE=$(mktemp)
    grep -v -F "$line_to_delete" "$0" > "$TMP_FILE"
    
    if [ $? -eq 0 ]; then
        mv "$TMP_FILE" "$0"
        chmod +x "$0"
        echo -e "\n${VERDE}✅ Renovación eliminada. El script se reiniciará.${FIN}"; sleep 3
        exec "$0" "$@"
    else
        echo -e "\n${ROJO}Error al intentar eliminar la línea.${FIN}"; sleep 3
        rm -f "$TMP_FILE"
    fi
}


# --- FUNCIÓN PARA VER LAS RENOVACIONES ---
ver_renovaciones() {
    echo -e "\n${CYAN}Calculando y generando la lista de renovaciones...${FIN}"
    
    local total_cobrado=0; local total_pendiente=0
    while IFS= read -r line; do
        if [ -z "$line" ]; then continue; fi
        local plan_id=$(echo "$line" | awk '{print $6}')
        local estado=$(echo "$line" | awk '{print $7}')
        local plan_details=$(_get_plan_details "$plan_id")
        local importe=$(echo "$plan_details" | awk '{print $1}')

        if [[ "$importe" =~ ^[0-9.]+$ ]]; then
            local estado_calc=$(echo "$estado" | tr -d '[:space:]' | tr '[:lower:]' '[:upper:]')
            if [[ "$estado_calc" == "S" ]]; then
                total_cobrado=$(echo "$total_cobrado + $importe" | bc)
            elif [[ "$estado_calc" == "N" ]]; then
                total_pendiente=$(echo "$total_pendiente + $importe" | bc)
            fi
        fi
    done < <(_get_data_only_block)

    local total_general=$(echo "$total_cobrado + $total_pendiente" | bc)

    echo -e "\n${MAGENTA}==================================================================${FIN}"
    echo -e "${BLANCO_BRILLANTE}                           RESUMEN FINANCIERO${FIN}"
    local tipo_cambio=$(_get_eur_usd_rate)
    if [ -n "$tipo_cambio" ]; then echo -e "${VERDE}     Tipo de Cambio: 1 EUR = ${tipo_cambio} \$${FIN}"; fi
    echo -e "${MAGENTA}==================================================================${FIN}"
    printf "%-14s|%18s |%18s\n" "CONCEPTO" "IMPORTE (EUR)" "IMPORTE (USD)"
    echo -e "${GRIS}------------------------------------------------------------------${FIN}"
    if [ -n "$tipo_cambio" ]; then
        printf "${VERDE}%-14s${FIN}|${BLANCO_BRILLANTE}%16.2f € ${FIN}|${BLANCO_BRILLANTE}%16.2f \$$FIN\n" "Cobrado" "$total_cobrado" "$(echo "$total_cobrado * $tipo_cambio" | bc)"
        printf "${AMARILLO}%-14s${FIN}|${BLANCO_BRILLANTE}%16.2f € ${FIN}|${BLANCO_BRILLANTE}%16.2f \$$FIN\n" "Pendiente" "$total_pendiente" "$(echo "$total_pendiente * $tipo_cambio" | bc)"
        echo -e "${GRIS}------------------------------------------------------------------${FIN}"
        printf "${CYAN}%-14s${FIN}|${BLANCO_BRILLANTE}%16.2f € ${FIN}|${BLANCO_BRILLANTE}%16.2f \$$FIN\n" "TOTAL" "$total_general" "$(echo "$total_general * $tipo_cambio" | bc)"
    else
        printf "${VERDE}%-14s${FIN}|${BLANCO_BRILLANTE}%16.2f € ${FIN}|${GRIS}%18s${FIN}\n" "Cobrado" "$total_cobrado" "N/A"
        printf "${AMARILLO}%-14s${FIN}|${BLANCO_BRILLANTE}%16.2f € ${FIN}|${GRIS}%18s${FIN}\n" "Pendiente" "$total_pendiente" "N/A"
        echo -e "${GRIS}------------------------------------------------------------------${FIN}"
        printf "${CYAN}%-14s${FIN}|${BLANCO_BRILLANTE}%16.2f € ${FIN}|${GRIS}%18s${FIN}\n" "TOTAL" "$total_general" "N/A"
    fi
    echo -e "${MAGENTA}==================================================================${FIN}"

    echo -e "\n${BLANCO_BRILLANTE}                                     LISTA DE RENOVACIONES${FIN}"
    echo -e "${MAGENTA}==========================================================================================================================${FIN}"
    printf "%-42s| %-12s| %-16s| %-5s| %-9s| %-9s| %-6s| %s\n" "CLIENTE - REFERENCIA (HILO)" "REF.SERVIDOR" "IP" "DÍA" "IMPORTE" "PLAN" "PAGADO" "DÍA AGR."
    echo -e "${GRIS}--------------------------------------------------------------------------------------------------------------------------${FIN}"

    local previous_chat_id="UNINITIALIZED"
    _get_data_only_block | sort -k8,8 -k1,1 -k5,5n | while read -r CLIENTE REFERENCIA REF_SERVIDOR IP DIA PLAN_ID ESTADO CHAT_ID_CLIENTE THREAD_ID_CLIENTE THREAD_NAME DIA_AGRUPADO; do
        if [ -z "$CLIENTE" ]; then continue; fi
        local plan_details=$(_get_plan_details "$PLAN_ID")
        local IMPORTE=$(echo "$plan_details" | awk '{print $1}')
        local current_chat_id=${CHAT_ID_CLIENTE:--}
        if [[ "$current_chat_id" != "$previous_chat_id" ]]; then
            if [[ "$previous_chat_id" != "UNINITIALIZED" ]]; then echo -e "${GRIS}..........................................................................................................................${FIN}"; fi
            if [[ "$current_chat_id" == "-" ]]; then printf "${CYAN}Grupo: Clientes sin Configuración de Telegram${FIN}\n"
            else printf "${VERDE}%s ${CYAN}- Grupo por Chat ID: %s${FIN}\n" "$CLIENTE" "$current_chat_id"; fi
        fi
        local hilo_plain=""; local hilo_colored=""
        if [ -n "$THREAD_NAME" ] && [ "$THREAD_NAME" != "-" ] && [ "$THREAD_NAME" != "$CLIENTE" ]; then hilo_plain=" (${THREAD_NAME//_/ })"; hilo_colored=$(printf " ${AMARILLO}(%s)" "${THREAD_NAME//_/ }"); fi
        local plain_text="... ${CLIENTE} - ${REFERENCIA}${hilo_plain}"
        local colored_text=$(printf "... ${BLANCO_BRILLANTE}%s ${GRIS}- ${CYAN}%s%b${FIN}" "$CLIENTE" "$REFERENCIA" "$hilo_colored")
        local padding=$(printf "%*s" "$(( 42 - ${#plain_text} ))" "")
        local estado_raw=$(echo "$ESTADO" | tr -d '[:space:]' | tr '[:lower:]' '[:upper:]')
        local color_estado=$([[ "$estado_raw" == "S" ]] && echo -e "${VERDE}S${FIN}" || echo -e "${AMARILLO}N${FIN}")
        printf "%b%s| %-12s| %-16s| %-5s| %-8s€ | %-9s| %-6s| %s\n" "$colored_text" "$padding" "$REF_SERVIDOR" "$IP" "$DIA" "$IMPORTE" "$PLAN_ID" "$color_estado" "${DIA_AGRUPADO:--}"
        previous_chat_id="$current_chat_id"
    done
    echo -e "${MAGENTA}==========================================================================================================================${FIN}"
}

# --- FUNCIÓN PARA ENVIAR MENSAJES A TELEGRAM ---
_enviar_telegram() {
    local MENSAJE="$1"; local CHAT_ID="$2"; local THREAD_ID="$3"
    local curl_cmd=(curl -sS -X POST "https://api.telegram.org/bot$TELEGRAM_BOT_TOKEN/sendMessage" -d chat_id="$CHAT_ID" -d text="$MENSAJE" -d parse_mode="Markdown")
    if [ -n "$THREAD_ID" ]; then curl_cmd+=(-d message_thread_id="$THREAD_ID"); fi
    "${curl_cmd[@]}" > /dev/null
}

# --- FUNCIÓN DE CICLO AUTOMÁTICO: REINICIA ESTADOS ---
_reiniciar_estados_pagados() {
    local FECHA_HOY=$(date +%Y-%m-%d); local DIA_DE_HOY=$(date +%d | sed 's/^0*//'); local SCRIPT_PATH="$0"
    local TEMP_SCRIPT=$(mktemp); local cambio_realizado=false
    awk -v fecha_hoy="$FECHA_HOY" -v dia_de_hoy="$DIA_DE_HOY" '
    function get_past_date(dia_renovacion) {
        cmd = "date -d \"$(date +%Y-%m-01) -1 month\" \"+%Y-%m\""; cmd | getline mes_anterior; close(cmd);
        return sprintf("%s-%02d", mes_anterior, dia_renovacion);
    }
    function get_current_date(dia_renovacion) {
        cmd = "date +%Y-%m"; cmd | getline mes_actual; close(cmd);
        return sprintf("%s-%02d", mes_actual, dia_renovacion);
    }
    {
        linea_a_escribir = $0;
        if (!/^#/ && NF > 0) {
            estado = $7;
            if (tolower(estado) == "s") {
                dia_renovacion = $5 + 0;
                fecha_renovacion_pasada = "";
                
                if (dia_de_hoy > dia_renovacion) {
                    fecha_renovacion_pasada = get_current_date(dia_renovacion);
                } else {
                    fecha_renovacion_pasada = get_past_date(dia_renovacion);
                }
                
                cmd_segundos_hoy = "date -d \"" fecha_hoy "\" +%s"; cmd_segundos_hoy | getline segundos_hoy; close(cmd_segundos_hoy);
                cmd_segundos_renovacion = "date -d \"" fecha_renovacion_pasada "\" +%s"; cmd_segundos_renovacion | getline segundos_renovacion_pasada; close(cmd_segundos_renovacion);
                dias_transcurridos = (segundos_hoy - segundos_renovacion_pasada) / 86400;

                if (dias_transcurridos == 5) {
                    $7 = "N";
                    linea_a_escribir = sprintf("%-20s %-15s %-8s %-17s %-5s %-8s %-6s %-18s %-6s %-20s %s", $1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11);
                    cambio_realizado = "true";
                }
            }
        }
        print linea_a_escribir;
    }
    END {
        if (cambio_realizado == "true") print "CAMBIO_REALIZADO" > "/dev/stderr";
    }' "$SCRIPT_PATH" > "$TEMP_SCRIPT" 2> >(read cambio)

    if [[ "$cambio" == "CAMBIO_REALIZADO" ]]; then mv "$TEMP_SCRIPT" "$SCRIPT_PATH"; chmod +x "$SCRIPT_PATH";
    else rm "$TEMP_SCRIPT"; fi
}

# --- FUNCIÓN PARA CONSTRUIR Y ENVIAR UNA NOTIFICACIÓN INDIVIDUAL ---
_construir_y_enviar_notificacion_individual() {
    local CLIENTE="$1" REFERENCIA="$2" REF_SERVIDOR="$3" IP="$4" DIA_RENOVACION="$5" IMPORTE="$6" ENLACE_PAGO="$7" DIAS_RESTANTES="$8" CHAT_ID_CLIENTE="$9" THREAD_ID_CLIENTE="${10}" THREAD_NAME="${11}"
    
    local servidor_display="$REFERENCIA"; if [ -n "$THREAD_NAME" ] && [ "$THREAD_NAME" != "-" ] && [ "$THREAD_NAME" != "$CLIENTE" ]; then servidor_display+=" (${THREAD_NAME//_/ })"; fi
    local MENSAJE
    if [ "$DIAS_RESTANTES" -eq 0 ]; then
        local enlace_pago_final=$([ -n "$ENLACE_PAGO" ] && [ "$ENLACE_PAGO" != "-" ] && printf "\n\n💳 [*REALIZAR PAGO*](%s)" "$ENLACE_PAGO" || echo "")
        MENSAJE=$(printf "🟥🟥🟥🟥🟥\n\n‼️ *ÚLTIMO AVISO DE PAGO* ‼️\n\n👤 Cliente: %s\n🖥️ Servidor: %s\n📦 Ref. Servidor: %s\n🌐 IP: %s\n\nEl pago de *%s€* para este servicio ha vencido. Si no se recibe el pago hoy, el servicio será suspendido mañana.%s\n\n_La reactivación tendrá un coste adicional de 50€._\n\n🟥🟥🟥🟥🟥🟥🟥🟥🟥🟥🟥🟥" "$CLIENTE" "$servidor_display" "$REF_SERVIDOR" "$IP" "$IMPORTE" "$enlace_pago_final")
    else
        local enlace_pago_texto=$([ "$DIAS_RESTANTES" -le 3 ] && [ -n "$ENLACE_PAGO" ] && [ "$ENLACE_PAGO" != "-" ] && printf "\n\n💳 [*REALIZAR PAGO*](%s)" "$ENLACE_PAGO" || echo "")
        
        local mensaje_extra=""
        if [ "$DIAS_RESTANTES" -ge 5 ]; then
            mensaje_extra+=$(printf "\n\n_Por favor, confirme en este chat si desea renovar el servicio._")
        fi
        if [ -n "$enlace_pago_texto" ]; then
            mensaje_extra+=$(printf "\n\n_Tras el pago, adjunte aquí el justificante indicando la referencia._")
        fi

        local footer_texto="_Recordatorio automático. Si ya ha pagado, puede omitirlo._"
        local BARRAS_COLOR=$([ "$DIAS_RESTANTES" -gt 5 ] && echo "🟩🟩🟩🟩🟩" || echo "🟧🟧🟧🟧🟧")
        MENSAJE=$(printf "%s\n\n🟦⬜ AVISO DE RENOVACIÓN ⬜🟦\n\n👤 Cliente: %s\n🖥️ Servidor: %s\n📦 Ref. Servidor: %s\n🌐 IP: %s\n\n💰 Cuota: %s€\n📆 Fecha de Renovación: Día %s\n⏳ Días Restantes: %s%s%s\n\n%s\n\n%s" "$BARRAS_COLOR" "$CLIENTE" "$servidor_display" "$REF_SERVIDOR" "$IP" "$IMPORTE" "$DIA_RENOVACION" "$DIAS_RESTANTES" "$enlace_pago_texto" "$mensaje_extra" "$footer_texto" "$BARRAS_COLOR")
    fi
    _enviar_telegram "$MENSAJE" "$CHAT_ID_CLIENTE" "$THREAD_ID_CLIENTE"
}

# --- FUNCIÓN DE CICLO AUTOMÁTICO: BUSCA Y ENVÍA NOTIFICACIONES ---
_ejecutar_ciclo_notificaciones() {
    local FECHA_HOY=$(date +%Y-%m-%d); local DIA_DE_HOY=$(date +%d | sed 's/^0*//'); local DIAS_AVISO_ADMIN=($DIAS_DE_AVISO)
    
    local LOCK_FILE_AGRUPADO="/tmp/lisaserver_grouped_sent_${DIA_DE_HOY}_$(date +%Y-%m)"
    if [ ! -f "$LOCK_FILE_AGRUPADO" ]; then
        local found_grouped=false
        while IFS= read -r line; do
            if [ -z "$line" ]; then continue; fi
            local DIA_AGRUPADO=$(echo "$line" | awk '{print $11}')
            if [[ "$DIA_AGRUPADO" == "$DIA_DE_HOY" ]]; then
                found_grouped=true
                read -r CLIENTE REFERENCIA REF_SERVIDOR IP DIA_RENOVACION PLAN_ID ESTADO CHAT_ID_CLIENTE THREAD_ID_CLIENTE THREAD_NAME _ <<< "$line"
                if [ "$CHAT_ID_CLIENTE" == "-" ] || [[ "$ESTADO" == "S" || "$ESTADO" == "s" ]]; then continue; fi
                if [ "$THREAD_ID_CLIENTE" == "-" ]; then THREAD_ID_CLIENTE=""; fi

                local plan_details=$(_get_plan_details "$PLAN_ID"); local IMPORTE=$(echo "$plan_details" | awk '{print $1}'); local ENLACE_PAGO=$(echo "$plan_details" | awk '{print $2}')
                
                local DIA_RENOVACION_LIMPIO=$(echo "$DIA_RENOVACION" | tr -d '[:space:]')
                local ANO_ACTUAL=$(date +%Y); local MES_ACTUAL=$(date +%m)
                local FECHA_RENOVACION_CALCULO=$([ "$DIA_DE_HOY" -gt "$DIA_RENOVACION_LIMPIO" ] && date -d "$(date +%Y-%m-01) +1 month" "+%Y-%m" || echo "$ANO_ACTUAL-$MES_ACTUAL")
                local FECHA_PROXIMA_RENOVACION=$(printf "%s-%02d" "$FECHA_RENOVACION_CALCULO" "$DIA_RENOVACION_LIMPIO")
                local DIAS_RESTANTES=$(( ($(date -d "$FECHA_PROXIMA_RENOVACION" +%s) - $(date -d "$FECHA_HOY" +%s)) / 86400 ))

                _construir_y_enviar_notificacion_individual "$CLIENTE" "$REFERENCIA" "$REF_SERVIDOR" "$IP" "$DIA_RENOVACION" "$IMPORTE" "$ENLACE_PAGO" "$DIAS_RESTANTES" "$CHAT_ID_CLIENTE" "$THREAD_ID_CLIENTE" "$THREAD_NAME"
            fi
        done < <(_get_data_only_block)
        if $found_grouped; then touch "$LOCK_FILE_AGRUPADO"; fi
    fi

    _get_data_only_block | while read -r CLIENTE REFERENCIA REF_SERVIDOR IP DIA_RENOVACION PLAN_ID ESTADO CHAT_ID_CLIENTE THREAD_ID_CLIENTE THREAD_NAME DIA_AGRUPADO; do
        if [ -z "$CLIENTE" ] || [[ "$ESTADO" == "S" || "$ESTADO" == "s" ]] || [ "$CHAT_ID_CLIENTE" == "-" ] || [ "${DIA_AGRUPADO:--}" != "-" ]; then continue; fi
        
        if [ "$THREAD_ID_CLIENTE" == "-" ]; then THREAD_ID_CLIENTE=""; fi
        local DIA_RENOVACION_LIMPIO=$(echo "$DIA_RENOVACION" | tr -d '[:space:]'); if ! [[ "$DIA_RENOVACION_LIMPIO" =~ ^[0-9]+$ ]]; then continue; fi
        local ANO_ACTUAL=$(date +%Y); local MES_ACTUAL=$(date +%m)
        local FECHA_RENOVACION_CALCULO=$([ "$DIA_DE_HOY" -gt "$DIA_RENOVACION_LIMPIO" ] && date -d "$(date +%Y-%m-01) +1 month" "+%Y-%m" || echo "$ANO_ACTUAL-$MES_ACTUAL")
        local FECHA_PROXIMA_RENOVACION=$(printf "%s-%02d" "$FECHA_RENOVACION_CALCULO" "$DIA_RENOVACION_LIMPIO")
        local DIAS_RESTANTES=$(( ($(date -d "$FECHA_PROXIMA_RENOVACION" +%s) - $(date -d "$FECHA_HOY" +%s)) / 86400 ))
        
        for DIA_AVISO in "${DIAS_AVISO_ADMIN[@]}"; do
            if [ "$DIAS_RESTANTES" -eq "$DIA_AVISO" ]; then
                local plan_details=$(_get_plan_details "$PLAN_ID"); local IMPORTE=$(echo "$plan_details" | awk '{print $1}'); local ENLACE_PAGO=$(echo "$plan_details" | awk '{print $2}')
                _construir_y_enviar_notificacion_individual "$CLIENTE" "$REFERENCIA" "$REF_SERVIDOR" "$IP" "$DIA_RENOVACION" "$IMPORTE" "$ENLACE_PAGO" "$DIAS_RESTANTES" "$CHAT_ID_CLIENTE" "$THREAD_ID_CLIENTE" "$THREAD_NAME"
                break
            fi
        done
    done
    
    local LOCK_FILE_MENSUAL="/tmp/lisaserver_monthly_summary_sent_$(date +%Y-%m)"
    if [[ "$DIA_DE_HOY" -eq 30 ]] && [ ! -f "$LOCK_FILE_MENSUAL" ]; then
        local clientes_unicos; mapfile -t clientes_unicos < <(_get_data_only_block | awk '{print $1}' | sort -u)
        for cliente in "${clientes_unicos[@]}"; do
            _enviar_resumen_cliente "$cliente"
        done
        touch "$LOCK_FILE_MENSUAL"
    fi
}


# --- FUNCIÓN PARA ENVIAR NOTIFICACIÓN MANUAL ---
_enviar_notificacion_base() {
    local tipo_notificacion="$1"
    if [ $(_get_data_only_block | wc -l) -eq 0 ]; then echo -e "\n${AMARILLO}No hay renovaciones para notificar.${FIN}"; return; fi
    local data_lines=(); local i=1; clear
    local titulo="--- Enviar Recordatorio (Simple) ---"
    if [ "$tipo_notificacion" == "--con-enlace" ]; then titulo="--- Enviar Recordatorio (CON Enlace de Pago) ---"
    elif [ "$tipo_notificacion" == "--ultimo-aviso" ]; then titulo="--- Enviar ÚLTIMO AVISO (Manual) ---"; fi
    echo -e "${BLANCO_BRILLANTE}${titulo}${FIN}\n${GRIS}----------------------------------${FIN}"
    while IFS= read -r line; do
        if [ -z "$line" ]; then continue; fi
        local cliente=$(echo "$line" | awk '{print $1}'); local referencia=$(echo "$line" | awk '{print $2}'); local dia=$(echo "$line" | awk '{print $5}'); local estado=$(echo "$line" | awk '{print $7}'); local chat_id=$(echo "$line" | awk '{print $8}'); local plan_id=$(echo "$line" | awk '{print $6}'); local dia_agrupado=$(echo "$line" | awk '{print $11}')
        local plan_details=$(_get_plan_details "$plan_id"); local enlace_pago=$(echo "$plan_details" | awk '{print $2}'); local status_indicator=""
        
        if [[ "${dia_agrupado:--}" != "-" ]]; then
            status_indicator="${CYAN} (Agrupado Día $dia_agrupado)${FIN}"
        elif [[ "$estado" == "S" || "$estado" == "s" ]]; then 
            status_indicator="${VERDE} (Pagado)${FIN}"
        elif [ "$chat_id" == "-" ]; then 
            status_indicator="${ROJO} (Sin Telegram)${FIN}"
        elif [[ "$tipo_notificacion" == "--con-enlace" || "$tipo_notificacion" == "--ultimo-aviso" ]] && [ "$enlace_pago" == "-" ]; then 
            status_indicator="${ROJO} (Sin Enlace de Pago)${FIN}"
        fi

        printf "   ${AMARILLO}%2d) ${CYAN}%s - %s ${GRIS}(Día: %s)%b${FIN}\n" "$i" "$cliente" "$referencia" "$dia" "$status_indicator"
        data_lines+=("$line"); i=$((i + 1))
    done < <(_get_data_only_block)
    echo -e "${GRIS}----------------------------------${FIN}"
    
    local choice; while true; do printf "› Elige una renovación para notificar (0 para cancelar): "; read choice; if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 0 ] && [ "$choice" -lt "$i" ]; then break; else echo -e "${ROJO}Opción no válida. Inténtalo de nuevo.${FIN}"; fi; done
    if [ "$choice" -eq 0 ]; then echo -e "\n${AMARILLO}Operación cancelada.${FIN}"; return; fi
    
    local selected_line="${data_lines[$((choice-1))]}"
    read -r CLIENTE REFERENCIA REF_SERVIDOR IP DIA PLAN_ID ESTADO CHAT_ID_CLIENTE THREAD_ID_CLIENTE THREAD_NAME DIA_AGRUPADO <<< "$selected_line"

    if [[ "${DIA_AGRUPADO:--}" != "-" ]]; then
        dialog --title "Aviso" --yesno "Este cliente pertenece a un grupo de notificación automática (Día $DIA_AGRUPADO) y no debería recibir avisos manuales.\n\n¿Quieres enviarle una notificación de todas formas?" 10 70
        if [ $? -ne 0 ]; then return; fi
    fi

    local plan_details=$(_get_plan_details "$PLAN_ID"); local IMPORTE=$(echo "$plan_details" | awk '{print $1}'); local ENLACE_PAGO=$(echo "$plan_details" | awk '{print $2}')
    if [ "$CHAT_ID_CLIENTE" == "-" ]; then echo -e "\n${ROJO}Error: Esta renovación no tiene un Chat ID de Telegram configurado.${FIN}"; return; fi
    if [[ "$tipo_notificacion" == "--con-enlace" || "$tipo_notificacion" == "--ultimo-aviso" ]] && [ "$ENLACE_PAGO" == "-" ]; then echo -e "\n${ROJO}Error: Has intentado enviar un enlace de pago, pero esta renovación no lo tiene configurado.${FIN}"; return; fi
    if [ "$THREAD_ID_CLIENTE" == "-" ]; then THREAD_ID_CLIENTE=""; fi
    
    local FECHA_HOY=$(date +%Y-%m-%d); local DIA_DE_HOY=$(date +%d | sed 's/^0*//'); local DIA_RENOVACION_LIMPIO=$(echo "$DIA" | tr -d '[:space:]')
    local ANO_ACTUAL=$(date +%Y); local MES_ACTUAL=$(date +%m)
    local FECHA_RENOVACION_CALCULO=$([ "$DIA_DE_HOY" -gt "$DIA_RENOVACION_LIMPIO" ] && date -d "$(date +%Y-%m-01) +1 month" "+%Y-%m" || echo "$ANO_ACTUAL-$MES_ACTUAL")
    local FECHA_PROXIMA_RENOVACION=$(printf "%s-%02d" "$FECHA_RENOVACION_CALCULO" "$DIA_RENOVACION_LIMPIO")
    local DIAS_RESTANTES=$(( ($(date -d "$FECHA_PROXIMA_RENOVACION" +%s) - $(date -d "$FECHA_HOY" +%s)) / 86400 ))

    _construir_y_enviar_notificacion_individual "$CLIENTE" "$REFERENCIA" "$REF_SERVIDOR" "$IP" "$DIA" "$IMPORTE" "$ENLACE_PAGO" "$DIAS_RESTANTES" "$CHAT_ID_CLIENTE" "$THREAD_ID_CLIENTE" "$THREAD_NAME"
    
    echo -e "\n${VERDE}✅ Notificación enviada (o intento de envío realizado).${FIN}"
}

# --- FUNCIÓN PARA ENVIAR RESUMEN A UN CLIENTE (BASE) ---
_enviar_resumen_cliente() {
    local CLIENTE_NOMBRE="$1"
    
    local datos_cliente; datos_cliente=$(_get_data_only_block | grep "^${CLIENTE_NOMBRE} ")
    if [ -z "$datos_cliente" ]; then return; fi
    
    local CHAT_ID=$(echo "$datos_cliente" | head -n 1 | awk '{print $8}')
    local THREAD_ID=$(echo "$datos_cliente" | head -n 1 | awk '{print $9}')
    if [ "$CHAT_ID" == "-" ]; then return; fi
    if [ "$THREAD_ID" == "-" ]; then THREAD_ID=""; fi

    local MENSAJE="📃 Resumen de tus Servicios Activos
    "
    local lineas_servicios=()

    while IFS= read -r line; do
        if [ -z "$line" ]; then continue; fi
        local REFERENCIA=$(echo "$line" | awk '{print $2}')
        local DIA=$(echo "$line" | awk '{print $5}')
        local PLAN_ID=$(echo "$line" | awk '{print $6}')
        local IMPORTE=$(_get_plan_details "$PLAN_ID" | awk '{print $1}')
        
        lineas_servicios+=("$(printf " • *%s*: Día *%s* - *%s€*" "$REFERENCIA" "$DIA" "$IMPORTE")")
    done <<< "$datos_cliente"
    
    MENSAJE+=$'\n'$(printf "%s\n" "${lineas_servicios[@]}")
    _enviar_telegram "$MENSAJE" "$CHAT_ID" "$THREAD_ID"
}

# --- FUNCIÓN PARA ENVIAR RESUMEN A CLIENTE (MANUAL) ---
_enviar_resumen_cliente_manual() {
    clear
    echo -e "${BLANCO_BRILLANTE}--- Enviar Resumen de Servicios a Cliente ---${FIN}"
    
    mapfile -t clientes_unicos < <(_get_data_only_block | awk '!seen[$1]++ {print $1}' | sort)

    if [ ${#clientes_unicos[@]} -eq 0 ]; then
        echo -e "\n${AMARILLO}No hay clientes en la lista.${FIN}"
        return
    fi
    
    echo -e "\nPor favor, elige un cliente:\n"
    local i=1
    for cliente in "${clientes_unicos[@]}"; do
        printf "  ${AMARILLO}%2d) ${CYAN}%s${FIN}\n" "$i" "$cliente"
        i=$((i+1))
    done
    echo ""

    local choice
    while true; do
        printf "› Introduce el número del cliente (0 para cancelar): "
        read choice
        if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 0 ] && [ "$choice" -lt "$i" ]; then
            break
        else
            echo -e "${ROJO}Opción no válida. Inténtalo de nuevo.${FIN}"
        fi
    done

    if [ "$choice" -eq 0 ]; then
        echo -e "\n${AMARILLO}Operación cancelada.${FIN}"
        return
    fi

    local cliente_elegido=${clientes_unicos[$((choice-1))]}
    
    echo -e "\n${CYAN}Enviando resumen a ${BLANCO_BRILLANTE}${cliente_elegido}${FIN}..."
    _enviar_resumen_cliente "$cliente_elegido"
    echo -e "${VERDE}✅ Resumen enviado.${FIN}"
}


# --- FUNCIÓN PARA ENVIAR RESUMEN DE ESTADO A TELEGRAM (ADMIN)---
_enviar_resumen_diario_telegram() {
    local titulo="▫️▫️▫️▫️▫️▫️▫️▫️▫️▫️
    📆 Resumen Diario de Renovaciones"
    local pendientes_sortable=()
    local pagados_formateados=()
    local proximo_mes_sortable=()
    
    local mes_actual_num=$(date +%-m)

    while IFS= read -r line; do
        if [ -z "$line" ]; then continue; fi
        
        local CLIENTE=$(echo "$line" | awk '{print $1}')
        local REFERENCIA=$(echo "$line" | awk '{print $2}')
        local DIA=$(echo "$line" | awk '{print $5}')
        local PLAN_ID=$(echo "$line" | awk '{print $6}')
        local ESTADO=$(echo "$line" | awk '{print $7}')
        
        local FECHA_HOY=$(date +%Y-%m-%d); local DIA_DE_HOY=$(date +%d | sed 's/^0*//'); local DIA_RENOVACION_LIMPIO=$(echo "$DIA" | tr -d '[:space:]')
        if ! [[ "$DIA_RENOVACION_LIMPIO" =~ ^[0-9]+$ ]]; then continue; fi
        local ANO_ACTUAL=$(date +%Y); local MES_ACTUAL_LOOP=$(date +%m)
        local FECHA_RENOVACION_CALCULO=$([ "$DIA_DE_HOY" -gt "$DIA_RENOVACION_LIMPIO" ] && date -d "$(date +%Y-%m-01) +1 month" "+%Y-%m" || echo "$ANO_ACTUAL-$MES_ACTUAL_LOOP")
        local FECHA_PROXIMA_RENOVACION=$(printf "%s-%02d" "$FECHA_RENOVACION_CALCULO" "$DIA_RENOVACION_LIMPIO")
        local DIAS_RESTANTES=$(( ($(date -d "$FECHA_PROXIMA_RENOVACION" +%s) - $(date -d "$FECHA_HOY" +%s)) / 86400 ))
        local MES_RENOVACION_NUM=$(date -d "$FECHA_PROXIMA_RENOVACION" +%-m)

        local plan_details=$(_get_plan_details "$PLAN_ID")
        local IMPORTE=$(echo "$plan_details" | awk '{print $1}')
        local estado_raw=$(echo "$ESTADO" | tr -d '[:space:]' | tr '[:lower:]' '[:upper:]')
        
        if [[ "$MES_RENOVACION_NUM" != "$mes_actual_num" ]]; then
            proximo_mes_sortable+=("$(printf "%04d;%s;%s;%s;%s" "$DIAS_RESTANTES" "$CLIENTE" "$REFERENCIA" "$IMPORTE" "$estado_raw")")
        elif [[ "$estado_raw" == "N" ]]; then
            pendientes_sortable+=("$(printf "%04d;%s;%s;%s" "$DIAS_RESTANTES" "$CLIENTE" "$REFERENCIA" "$IMPORTE")")
        else
            pagados_formateados+=("$(printf ". %s %s" "$CLIENTE" "$REFERENCIA")")
        fi
    done < <(_get_data_only_block)

    local MENSAJE="${titulo}"
    
    if [ ${#pendientes_sortable[@]} -gt 0 ]; then
        MENSAJE+=$'\n\n'"*--- ⏳ PENDIENTES DE PAGO (Este Mes) ---*"
        local IFS=$'\n'; local sorted_pendientes=($(sort -n <<<"${pendientes_sortable[*]}")); unset IFS
        local lineas_pendientes_formateadas=()
        for item in "${sorted_pendientes[@]}"; do
            local dias=$(echo "$item" | cut -d';' -f1 | sed 's/^0*//'); local cliente=$(echo "$item" | cut -d';' -f2); local referencia=$(echo "$item" | cut -d';' -f3); local importe=$(echo "$item" | cut -d';' -f4)
            lineas_pendientes_formateadas+=("$(printf ". %s %s: *%d días* - %s€" "$cliente" "$referencia" "$dias" "$importe")")
        done
        local bloque_pendientes
        bloque_pendientes=$(printf "%s\n" "${lineas_pendientes_formateadas[@]}")
        MENSAJE+=$'\n'"${bloque_pendientes}"
    fi
    
    if [ ${#pagados_formateados[@]} -gt 0 ]; then
        MENSAJE+=$'\n\n'"*--- ✅ PAGADOS (Este Mes) ---*"
        MENSAJE+=$'\n'$(printf "%s\n" "${pagados_formateados[@]}")
    fi

    if [ ${#proximo_mes_sortable[@]} -gt 0 ]; then
        MENSAJE+=$'\n\n'"*--- 🗓️ PRÓXIMO MES ---*"
        local IFS=$'\n'; local sorted_proximo_mes=($(sort -n <<<"${proximo_mes_sortable[*]}")); unset IFS
        local lineas_proximo_mes_formateadas=()
        for item in "${sorted_proximo_mes[@]}"; do
            local dias=$(echo "$item" | cut -d';' -f1 | sed 's/^0*//'); local cliente=$(echo "$item" | cut -d';' -f2); local referencia=$(echo "$item" | cut -d';' -f3); local importe=$(echo "$item" | cut -d';' -f4); local estado=$(echo "$item" | cut -d';' -f5)
            local emoji=$([[ "$estado" == "N" ]] && echo "⏳" || echo "✅")
            lineas_proximo_mes_formateadas+=("$(printf ". %s %s %s: *%d días* - %s€" "$emoji" "$cliente" "$referencia" "$dias" "$importe")")
        done
        MENSAJE+=$'\n'$(printf "%s\n" "${lineas_proximo_mes_formateadas[@]}")
    fi

    if [ ${#pendientes_sortable[@]} -eq 0 ] && [ ${#pagados_formateados[@]} -eq 0 ] && [ ${#proximo_mes_sortable[@]} -eq 0 ]; then
        MENSAJE+=$'\n\n'"_No se encontraron renovaciones._"
    elif [ ${#pendientes_sortable[@]} -eq 0 ]; then
        MENSAJE+=$'\n\n'"*--- ⏳ PENDIENTES DE PAGO (Este Mes) ---*"
        MENSAJE+=$'\n'"✅ _Todas las renovaciones de este mes están al día._"
    fi
    
    _enviar_telegram "$MENSAJE" "$RESUMEN_CHAT_ID" "$RESUMEN_HILO_ID"
    echo -e "\n${VERDE}✅ Resumen de estado enviado a Telegram.${FIN}"
}

# --- FUNCIÓN PARA CONFIGURAR DÍAS DE NOTIFICACIÓN ---
configurar_dias_notificacion() {
    clear; echo -e "${BLANCO_BRILLANTE}--- Configurar Días de Notificación Automática ---${FIN}"; echo; echo "Aquí puedes definir cuántos días ANTES de la fecha de renovación"; echo "se enviará una notificación automática."
    echo; echo -e "Configuración actual: ${AMARILLO}${DIAS_DE_AVISO}${FIN}"; echo; echo "Introduce los nuevos días separados por espacios (ej: 7 3 1 0)."; echo "Presiona [Enter] sin escribir nada para cancelar y mantener la configuración actual."; echo
    printf "› Nueva configuración: "; read nuevos_dias; if [ -z "$nuevos_dias" ]; then echo -e "\n${AMARILLO}No se han realizado cambios.${FIN}"; sleep 2; return; fi
    local dias_validos=true; for dia in $nuevos_dias; do if ! [[ "$dia" =~ ^[0-9]+$ ]]; then dias_validos=false; break; fi; done
    if ! $dias_validos; then echo -e "\n${ROJO}Error: Solo se permiten números separados por espacios.${FIN}"; sleep 3; return; fi
    local TMP_SCRIPT=$(mktemp); sed "s/^DIAS_DE_AVISO=.*/DIAS_DE_AVISO=\"$nuevos_dias\"/" "$0" > "$TMP_SCRIPT"
    if [ $? -eq 0 ] && [ -s "$TMP_SCRIPT" ]; then mv "$TMP_SCRIPT" "$0"; chmod +x "$0"
        echo -e "\n${VERDE}✅ Configuración de días de aviso actualizada.${FIN}"; echo -e "${AMARILLO}AVISO: Reinicia el proceso automático para aplicar los cambios.${FIN}"; sleep 4; exec "$0" "$@"; else
        rm -f "$TMP_SCRIPT"; echo -e "\n${ROJO}Error: No se pudo modificar el script.${FIN}"; sleep 3; fi
}

# --- FUNCIÓN PARA INICIAR/CAMBIAR PROCESO PROGRAMADO ---
programar_y_lanzar_proceso() {
    clear
    echo -e "${BLANCO_BRILLANTE}--- Programar Notificación a una Hora Fija Diaria ---${FIN}"
    echo
    echo "Esta opción iniciará un proceso autónomo que se ejecutará todos los días"
    echo "a la hora que especifiques."
    echo
    
    local target_time
    while true; do
        printf "› Introduce la hora de notificación (formato 24h HH:MM, ej: 09:30): "
        read target_time
        if [[ "$target_time" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]]; then
            break
        else
            echo -e "${ROJO}Error: Formato de hora no válido. Usa HH:MM.${FIN}"
        fi
    done

    echo -e "\n${CYAN}Deteniendo cualquier proceso automático anterior...${FIN}"
    pkill -f "${0##*/} --run-daemon"
    sleep 2

    echo -e "\n${CYAN}Iniciando el nuevo proceso programado para las ${target_time}...${FIN}"
    nohup "$0" --run-daemon "$target_time" > /dev/null 2>&1 &
    
    sleep 1
    if pgrep -f "${0##*/} --run-daemon ${target_time}" > /dev/null; then
        echo -e "${VERDE}¡Éxito! El proceso se está ejecutando y se activará todos los días a las ${target_time}.${FIN}"
    else
        echo -e "${ROJO}Error: No se pudo iniciar el proceso programado.${FIN}"
    fi
}


# --- FUNCIÓN PARA DETENER EL PROCESO AUTOMÁTICO ---
detener_proceso_automatico() {
    clear
    echo -e "${BLANCO_BRILLANTE}--- Detener Proceso de Notificaciones Automáticas ---${FIN}"
    if pgrep -f "${0##*/} --run-daemon" > /dev/null; then
        echo -e "\n${CYAN}Deteniendo el proceso...${FIN}"
        pkill -f "${0##*/} --run-daemon"
        sleep 1
        if ! pgrep -f "${0##*/} --run-daemon" > /dev/null; then
            echo -e "${VERDE}¡Éxito! El proceso automático ha sido detenido.${FIN}"
        else
            echo -e "${ROJO}Error: No se pudo detener el proceso.${FIN}"
        fi
    else
        echo -e "\n${VERDE}No hay ningún proceso automático en ejecución.${FIN}"
    fi
}

# --- FUNCIÓN PARA EDITAR BLOQUES DE DATOS ---
_edit_block() {
    local block_type="$1"; local edit_function; local success_message
    if [ "$block_type" == "renovaciones" ]; then
        edit_function=_get_full_edit_block
        success_message="✅ Datos de renovaciones actualizados."
    else
        edit_function=_get_full_planes_pago_edit_block
        success_message="✅ Planes de pago actualizados."
    fi

    echo -e "${CYAN}› Preparando el editor...${FIN}"; sleep 1
    local TMP_EDIT_FILE=$(mktemp)
    "$edit_function" > "$TMP_EDIT_FILE"
    
    nano "$TMP_EDIT_FILE"
    if [ $? -eq 0 ]; then
        local start_marker=$(head -n 1 "$TMP_EDIT_FILE")
        local end_marker=$(tail -n 1 "$TMP_EDIT_FILE")
        local temp_script_head=$(mktemp)
        sed "/^$(echo $start_marker | sed 's/[&/\]/\\&/g')/Q" "$0" > "$temp_script_head"
        local temp_script_tail=$(mktemp)
        sed "1,/^$(echo $end_marker | sed 's/[&/\]/\\&/g')/d" "$0" > "$temp_script_tail"
        cat "$temp_script_head" "$TMP_EDIT_FILE" "$temp_script_tail" > "$0"
        rm "$temp_script_head" "$TMP_EDIT_FILE" "$temp_script_tail"
        
        chmod +x "$0"
        echo -e "\n${VERDE}${success_message}${FIN}"
        echo -e "${AMARILLO}AVISO: Reinicia el proceso automático para aplicar los cambios.${FIN}"; sleep 4
        exec "$0" "$@"
    else
        rm "$TMP_EDIT_FILE"
        echo -e "\n${AMARILLO}Edición cancelada. No se han guardado cambios.${FIN}"
        printf "\nPulsa [Enter] para volver al menú..."; read
    fi
}

# --- AVISO LEGAL ---
show_legal_notice() {
    clear; echo -e "${AMARILLO}=======================================================================${FIN}\n${BLANCO_BRILLANTE}                           AVISO LEGAL E DE USO${FIN}\n${AMARILLO}=======================================================================${FIN}\n\n${CYAN}LisaServer.com${FIN} ${BLANCO_BRILLANTE}ofrece servicios de alquiler de infraestructura de servidores y asistencia en la instalación de software de terceros, actuando siempre bajo petición expresa del cliente.\n\nEl ${ROJO}cliente es el único y exclusivo responsable${FIN} ${BLANCO_BRILLANTE}de todo el contenido, datos, aplicaciones y ficheros que aloje, procese o transmita a través de los servidores contratados. Es obligación del cliente garantizar que posee todos los ${AMARILLO}derechos de autor, licencias o permisos legales${FIN} ${BLANCO_BRILLANTE}necesarios para la totalidad del material que gestiona en nuestros sistemas.\n\nNuestra empresa proporciona la plataforma tecnológica, pero no supervisa, aprueba ni se hace responsable del uso que se le dé. ${CYAN}LisaServer.com${FIN} ${BLANCO_BRILLANTE}opera como un mero intermediario técnico y queda eximida de cualquier tipo de responsabilidad derivada del ${ROJO}uso ilícito o no autorizado${FIN} ${BLANCO_BRILLANTE}de contenido protegido por propiedad intelectual. Cualquier reclamación o disputa legal será responsabilidad íntegra del titular del contrato del servicio.\n\n${GRIS}-----------------------------------------------------------------------${FIN}\nSe informa que ${CYAN}LisaServer.com${FIN} ${BLANCO_BRILLANTE}es una marca comercial y filial que opera bajo la entidad legal ${MAGENTA}AthosFera, LLD${BLANCO_BRILLANTE}.${FIN}\n${AMARILLO}=======================================================================${FIN}"; read -p $'\nPresiona ENTER para volver al menú...'
}

# --- LÓGICA PRINCIPAL DEL SCRIPT ---

# Esta sección se ejecuta cuando el script es llamado para correr en segundo plano
if [[ "$1" == "--run-daemon" ]]; then
    TARGET_TIME="$2"
    if [ -z "$TARGET_TIME" ]; then exit 1; fi

    while true; do
        NOW_SECS=$(date +%s)
        TARGET_TODAY_SECS=$(date -d "$TARGET_TIME" +%s)

        if [ "$NOW_SECS" -gt "$TARGET_TODAY_SECS" ]; then
            TARGET_NEXT_SECS=$(date -d "tomorrow $TARGET_TIME" +%s)
        else
            TARGET_NEXT_SECS=$TARGET_TODAY_SECS
        fi

        SLEEP_DURATION=$((TARGET_NEXT_SECS - NOW_SECS))
        
        if [ "$SLEEP_DURATION" -lt 0 ]; then SLEEP_DURATION=0; fi
        
        sleep "$SLEEP_DURATION"
        
        _reiniciar_estados_pagados
        _ejecutar_ciclo_notificaciones
        
        sleep 61
    done
    exit 0
fi

if [[ "$1" == "--send-summary" ]]; then
    _enviar_resumen_diario_telegram; exit 0
fi

check_and_install_dependencies

while true; do
    clear; echo; echo
    # Título
    echo -e "         ${VERDE}██╗     ██╗███████╗ █████╗${FIN}"
    echo -e "         ${VERDE}██║     ██║██╔════╝██╔══██╗${FIN}"
    echo -e "         ${VERDE}██║     ██║███████╗███████║${FIN}"
    echo -e "         ${VERDE}██║     ██║╚════██║██╔══██║${FIN}"
    echo -e "         ${VERDE}███████╗██║███████║██║  ██║${FIN}"
    echo -e "         ${VERDE}╚══════╝╚═╝╚══════╝╚═╝  ╚═╝${FIN}"
    echo -e "         ${BLANCO_BRILLANTE}S  E  R  V  E  R${FIN}"
    echo -e "  ${MAGENTA}===================================================${FIN}"
    echo -e "      ${BLANCO_BRILLANTE}Panel de Control y Seguimiento de Renovaciones${FIN}"
    echo -e "  ${MAGENTA}===================================================${FIN}\n"

    echo "        Por favor, elige una opción:"
    
    echo -e "\n        ${CYAN}--- PROCESO AUTOMÁTICO ---${FIN}"
    echo -e "        ${AMARILLO} 1) ${VERDE}●${FIN} ${BLANCO_BRILLANTE}Iniciar / Cambiar Notificación Programada${FIN}"
    echo -e "        ${AMARILLO} 2) ${ROJO}●${FIN} ${BLANCO_BRILLANTE}Detener Proceso Automático${FIN}"
    
    echo -e "\n        ${CYAN}--- Gestión de Clientes ---${FIN}"
    echo -e "        ${AMARILLO} 3) ${CYAN}●${FIN} ${BLANCO_BRILLANTE}Ver Renovaciones${FIN}"
    echo -e "        ${AMARILLO} 4) ${VERDE}●${FIN} ${BLANCO_BRILLANTE}Añadir Renovación${FIN}"
    echo -e "        ${AMARILLO} 5) ${CYAN}●${FIN} ${BLANCO_BRILLANTE}Editar Renovaciones${FIN}"
    echo -e "        ${AMARILLO} 6) ${ROJO}●${FIN} ${BLANCO_BRILLANTE}Eliminar Renovación${FIN}"

    echo -e "\n        ${CYAN}--- Notificaciones Manuales ---${FIN}"
    echo -e "        ${AMARILLO} 7) ${CYAN}●${FIN} ${BLANCO_BRILLANTE}Enviar Recordatorio (Simple)${FIN}"
    echo -e "        ${AMARILLO} 8) ${CYAN}●${FIN} ${BLANCO_BRILLANTE}Enviar Recordatorio ${VERDE}(CON Pago)${FIN}"
    echo -e "        ${AMARILLO} 9) ${ROJO}●${FIN} ${BLANCO_BRILLANTE}Enviar ÚLTIMO AVISO${FIN}"
    echo -e "        ${AMARILLO}10) ${AZUL_CLARO}●${FIN} ${BLANCO_BRILLANTE}Enviar Resumen de Estado (Admin)${FIN}"
    echo -e "        ${AMARILLO}11) ${VERDE}●${FIN} ${BLANCO_BRILLANTE}Enviar Resumen a Cliente${FIN}"

    echo -e "\n        ${CYAN}--- Configuración ---${FIN}"
    echo -e "        ${AMARILLO}12) ${CYAN}●${FIN} ${BLANCO_BRILLANTE}Configurar Días de Aviso${FIN}"
    echo -e "        ${AMARILLO}13) ${VERDE}●${FIN} ${BLANCO_BRILLANTE}Editar Planes de Pago${FIN}"

    echo -e "\n        ${AMARILLO}99) ${VERDE}●${FIN} ${BLANCO_BRILLANTE}Aviso Legal${FIN}"
    echo -e "        ${AMARILLO} 0) ${ROJO}●${FIN} ${BLANCO_BRILLANTE}Salir${FIN}"
    echo -e "\n  ${MAGENTA}---------------------------------------------------${FIN}"
    printf "   ${CYAN}› Selecciona una opción y presiona ENTER: ${FIN}"; read OPCION

    case $OPCION in
        1) programar_y_lanzar_proceso; printf "\nPulsa [Enter] para volver al menú..."; read ;;
        2) detener_proceso_automatico; printf "\nPulsa [Enter] para volver al menú..."; read ;;
        3) ver_renovaciones; printf "\nPulsa [Enter] para volver al menú..."; read ;;
        4) anadir_renovacion ;;
        5) _edit_block "renovaciones" ;;
        6) eliminar_renovacion ;;
        7) _enviar_notificacion_base; printf "\nPulsa [Enter] para volver al menú..."; read ;;
        8) _enviar_notificacion_base --con-enlace; printf "\nPulsa [Enter] para volver al menú..."; read ;;
        9) _enviar_notificacion_base --ultimo-aviso; printf "\nPulsa [Enter] para volver al menú..."; read ;;
        10) _enviar_resumen_diario_telegram; printf "\nPulsa [Enter] para volver al menú..."; read ;;
        11) _enviar_resumen_cliente_manual; printf "\nPulsa [Enter] para volver al menú..."; read ;;
        12) configurar_dias_notificacion ;;
        13) _edit_block "planes" ;;
        99) show_legal_notice ;;
        0) echo -e "\n${CYAN}Saliendo...${FIN}\n"; exit 0 ;;
        *) echo -e "\n${ROJO}❌ Opción no válida.${FIN}"; sleep 2 ;;
    esac
done
exit 0

# === INSTRUCCIONES PARA EDITAR DATOS DE RENOVACIONES (Opción 5 del menú) =================================
#
# ✏️  Modifica aquí los datos de cada cliente.
# - Para cambiar el importe o el enlace de pago, usa la Opción 13 del menú (Editar Planes de Pago).
# - COLUMNAS: Cliente, Referencia, Ref.Serv, IP, Dia, PlanID, Pagado, ChatID, HiloID, NombreHilo, DiaAgrupado
#
# --- Cómo usar el editor NANO ---
# - GUARDAR CAMBIOS:      Pulsa [Ctrl] + [O], luego [Enter].
# - SALIR (tras guardar): Pulsa [Ctrl] + [X].
# - CANCELAR (sin guardar): Pulsa [Ctrl] + [X], y luego la tecla [N].
#
# --- INICIO DE DATOS ---
# Cliente              Referencia      Ref.Serv  IP                 Dia   PlanID   Pagado ChatID              HiloID NombreHilo           DiaAgr.
#-------------------- --------------- --------- ----------------- ----- -------- ------ ------------------ ------ -------------------- -------
TIRA.FOO             Lisa00-Main     L02       45.140.189.38     15    P125     S      -1002586268233     3      TIRA.FOO             -
TIRA.FOO             Lisa01          L04       193.176.244.7     02    P300     S      -1002586268233     3      TIRA.FOO             -
TIRA.FOO             Lisa02          L04       62.233.36.44      02    P300     S      -1002586268233     3      TIRA.FOO             -
TIRA.FOO             Lisa03          L04       193.176.244.81    02    P300     S      -1002586268233     3      TIRA.FOO             -
TIRA.FOO             Lisa04-VOD      L04       45.94.220.25      06    P300     S      -1002586268233     3      TIRA.FOO             -
MOSQUETEROS          Mos-A1          L05       45.140.143.17     10    P400     S      -1002720645386     49     MOSQUETEROS          -
MOSQUETEROS          Mos-A2          L04       62.233.36.33      30    P400     N      -1002720645386     49     MOSQUETEROS          -
OCULUS               Ocl-A1          L05       45.94.222.211     25    P400     N      -1002862655277     4      OCULUS               -
OLENTZERO            Zero-A2         L03       45.94.222.100     01    P285     S      -1002791999819     2      XEXU                 25
GUILLE               Zero-A3         L04       193.176.244.81    01    P350     S      -1002812972702     2      OLENZTZERO           -
OLENTZERO            Zero-A4         L03       146.19.162.74     01    P285     S      -1002791999819     2      XEXU                 25
LisaFree             LisaFree        L04       45.94.222.71      15    GRATIS   N      -                  -      -                    -
# --- FIN DE DATOS ---

# === INSTRUCCIONES PARA EDITAR PLANES DE PAGO (Opción 13 del menú) =====================================
#
# ✏️  Modifica aquí los planes de pago. Cualquier cambio se aplicará a todos los clientes con ese PlanID.
# - IMPORTANTE: No uses espacios en el PlanID ni en la Descripción (usa guiones_bajos).
# - COLUMNAS: PlanID, Importe, EnlacePago, Descripción
#
# --- Cómo usar el editor NANO ---
# - GUARDAR CAMBIOS:      Pulsa [Ctrl] + [O], luego [Enter].
# - SALIR (tras guardar): Pulsa [Ctrl] + [X].
# - CANCELAR (sin guardar): Pulsa [Ctrl] + [X], y luego la tecla [N].
#
# --- INICIO DE PLANES DE PAGO ---
# PlanID   Importe  EnlacePago                                       Descripción
# -------- -------- ------------------------------------------------ --------------------
GRATIS   0        -                                                 Servicio_Gratuito
P125     125      https://buy.stripe.com/dRmbJ10A48xlf3c1y8dnW0D    Servidor_Basico_125
P285     285      https://buy.stripe.com/7sY9AT1E8cNB2gq7WwdnW0l    Servidor_Basico_285
P300     300      https://buy.stripe.com/3cIcN55UodRF9ISa4EdnW0p    Servidor_Estandar_300
P332     332.50   https://buy.stripe.com/cNi3cveqU7thcV4b8IdnW0F    Servidor_Avanzado_332
P350     350      https://buy.stripe.com/8x25kD4QkdRFaMW2CcdnW0t    Avanzad0_350
P400     400      https://buy.stripe.com/fZu4gzdmQdRFf3cb8IdnW0h    Servidor_Avanzado_400
# --- FIN DE PLANES DE PAGO ---
