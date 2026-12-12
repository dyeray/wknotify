FROM registry.fedoraproject.org/fedora:44

COPY build-packages.txt /tmp/
RUN dnf install -y $(cat /tmp/build-packages.txt) && dnf clean all

WORKDIR /workspace
CMD ["sh", "build-project.sh"]
