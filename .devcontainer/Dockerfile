FROM ghdl/ghdl:6.0.0-mcode-ubuntu-24.04

RUN apt update -qq
RUN apt install -y python3-pip make build-essential curl git
RUN pip install vunit-hdl --break-system-packages
RUN pip install teroshdl --break-system-packages
