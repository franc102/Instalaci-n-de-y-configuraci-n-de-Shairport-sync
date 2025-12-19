#!/bin/bash
# Script de configuración para shairport-sync 
set -e
echo "Cambia la contraseña fuera de este scrip"
sleep 10
function servi {
    echo "Creando servicio systemd para shairport-sync..."

    sudo tee /etc/systemd/system/shairport-sync.service > /dev/null << EOF
[Unit]
Description=Shairport Sync - AirPlay Audio Receiver
After=sound.target
Requires=avahi-daemon.service
After=avahi-daemon.service
Wants=network-online.target
After=network.target network-online.target

[Service]
ExecStart=/usr/local/bin/shairport-sync --log-to-syslog
User=orangepi
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

    sudo systemctl daemon-reload
    sudo systemctl enable shairport-sync
    sudo systemctl restart shairport-sync

    echo "Servicio shairport-sync creado y iniciado correctamente."
}

function limpiar_binarios_antiguos {
    echo "=== Limpiando binarios e instalaciones anteriores ==="
    
    # Detener y deshabilitar servicio anterior
    if systemctl is-active --quiet shairport-sync; then
        echo "Deteniendo servicio shairport-sync..."
        sudo systemctl stop shairport-sync
    fi
    
    if systemctl is-enabled --quiet shairport-sync 2>/dev/null; then
        echo "Deshabilitando servicio shairport-sync..."
        sudo systemctl disable shairport-sync
    fi
    
    # Eliminar archivo de servicio anterior
    if [ -f /etc/systemd/system/shairport-sync.service ]; then
        echo "Eliminando archivo de servicio anterior..."
        sudo rm -f /etc/systemd/system/shairport-sync.service
    fi
    
    # Eliminar binarios anteriores
    if [ -f /usr/local/bin/shairport-sync ]; then
        echo "Eliminando binario anterior de shairport-sync..."
        sudo rm -f /usr/local/bin/shairport-sync
    fi
    
    # Eliminar binarios de nqptp si existen
    if [ -f /usr/local/bin/nqptp ]; then
        echo "Eliminando binario anterior de nqptp..."
        sudo rm -f /usr/local/bin/nqptp
    fi
    
    # Eliminar directorios de compilación anteriores
    if [ -d "nqptp" ]; then
        echo "Eliminando directorio nqptp..."
        rm -rf nqptp
    fi
    
    if [ -d "shairport-sync" ]; then
        echo "Eliminando directorio shairport-sync..."
        rm -rf shairport-sync
    fi
    
    # Recargar systemd
    sudo systemctl daemon-reload
    sudo systemctl daemon-reexec
    
    echo "✓ Limpieza de binarios antiguos completada"
    echo ""
}

function instalacion_shair {
    echo -n "Bienvenido, por favor ingresa el nombre del host: "
    read nombre
    
    if [ -z "$nombre" ]; then
        echo "Error: Debes ingresar un nombre de host"
        exit 1
    fi

    echo "Actualizando sistema..."
    sudo apt-get update -y
    sudo apt-get upgrade -y
    sleep 3

    echo "Instalando dependencias..."
    sudo apt install --no-install-recommends build-essential git autoconf automake libtool \
        libpopt-dev libconfig-dev libasound2-dev avahi-daemon libavahi-client-dev libssl-dev libsoxr-dev \
        libplist-dev libsodium-dev libavutil-dev libavcodec-dev libavformat-dev uuid-dev libgcrypt-dev xxd libmosquitto-dev -y
    sleep 2

    echo "Clonando y configurando nqptp..."
    if [ -d "nqptp" ]; then
        echo "Directorio nqptp ya existe, eliminando..."
        rm -rf nqptp
    fi
    git clone https://github.com/mikebrady/nqptp.git
    cd nqptp
    autoreconf -fi
    ./configure --with-systemd-startup
    make
    sudo make install
    sudo systemctl enable nqptp
    sudo systemctl start nqptp
    cd ..

    echo "Verificando nqptp..."
    sudo systemctl status nqptp --no-pager || echo "Advertencia: verifica nqptp manualmente"

    echo "Si detectas un error, detén este script presionando Ctrl+C en los próximos 7 segundos..."
    sleep 7

    echo "Clonando y configurando shairport-sync..."
    if [ -d "shairport-sync" ]; then
        echo "Directorio shairport-sync ya existe, eliminando..."
        rm -rf shairport-sync
    fi
    git clone https://github.com/mikebrady/shairport-sync.git
    cd shairport-sync
    git checkout development
    autoreconf -fi
    ./configure --sysconfdir=/etc --with-alsa --with-soxr --with-avahi --with-ssl=openssl \
        --with-systemd --with-stdout --with-metadata --with-mqtt-client
    make
    sudo make install
    cd ..

    echo "Configurando hostname..."
    sudo hostnamectl set-hostname "$nombre"

    echo "Editando /etc/hosts..."
    sudo sed -i "s/^127\.0\.1\.1.*/127.0.1.1 $nombre/" /etc/hosts
    sudo sed -i "s/^::1.*/::1 localhost $nombre ip6-localhost ip6-loopback/" /etc/hosts

    echo "Configurando shairport-sync..."
    if [ -f /etc/shairport-sync.conf ]; then
        sudo sed -i 's|//\s*output_device = "default";|output_device = "hw";|' /etc/shairport-sync.conf
        sudo sed -i 's|//\s*output_format = "auto";|output_format = "S16_LE";|' /etc/shairport-sync.conf
    else
        echo "⚠️ Advertencia: /etc/shairport-sync.conf no existe"
    fi


    echo "Habilitando shairport-sync..."
    servi
    
    echo "✓ Instalación completada"
}

# Ejecutar funciones en el ORDEN CORRECTO
echo "=== Instalación de shairport-sync ==="
echo ""
limpiar_binarios_antiguos
instalacion_shair

echo ""
echo "=== Sistema configurado correctamente ==="
echo "El sistema se reiniciará en 10 segundos..."
echo "Presiona Ctrl+C para cancelar"
sleep 10
sudo reboot