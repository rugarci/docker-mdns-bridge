FROM alpine:3.22
RUN apk add --no-cache socat
COPY run.sh /run.sh
RUN chmod +x /run.sh
ENV INTERVAL=60
VOLUME ["/out"]
ENTRYPOINT ["/run.sh"]
