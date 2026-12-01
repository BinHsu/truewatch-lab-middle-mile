# The lab's probe (scripts/probe.py) and the load-ramp generators (scripts/mm/ramp-gen.py, http-ramp-gen.py). Context staged by up.sh / chapter.sh.
FROM python:3.12.7-slim@sha256:60d9996b6a8a3689d36db740b49f4327be3be09a21122bd02fb8895abb38b50d
COPY probe.py ramp-gen.py http-ramp-gen.py /p/
ENTRYPOINT ["python3", "-I"]
