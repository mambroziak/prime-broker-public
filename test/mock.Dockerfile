# The mock systems, and a git client for the tests. Holds one repository, served by git's own HTTP server.
ARG PYTHON_IMAGE=python:3-alpine
FROM ${PYTHON_IMAGE}
RUN apk add --no-cache git git-daemon
RUN git init -q -b main /tmp/app && cd /tmp/app \
 && git config user.name test && git config user.email test@example.com \
 && for n in 1 2 3; do head -c 2000000 /dev/urandom > "file$n" && git add . && git commit -q -m "Commit $n"; done \
 && git clone -q --bare /tmp/app /repos/acme/app.git && rm -rf /tmp/app
COPY mock.py /mock.py
CMD ["python", "/mock.py"]
