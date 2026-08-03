FROM ghdl/ghdl:6.0.0-mcode-ubuntu-24.04

RUN apt update -qq
RUN apt install -y python3-pip make build-essential curl git openssh-client

# VUnit and TerosHDL.
RUN pip install vunit-hdl --break-system-packages
RUN pip install teroshdl --break-system-packages

# RISC-V's GNU toolchain.
WORKDIR /root
RUN curl -LO https://github.com/riscv-collab/riscv-gnu-toolchain/releases/download/2026.07.15/riscv32-elf-ubuntu-24.04-gcc.tar.xz
RUN xz -d riscv32-elf-ubuntu-24.04-gcc.tar.xz && \
    tar -xvf riscv32-elf-ubuntu-24.04-gcc.tar && \
    rm -f riscv32-elf-ubuntu-24.04-gcc.tar

ENV PATH "$PATH:/root/riscv/bin"