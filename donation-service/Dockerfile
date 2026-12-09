FROM golang:1.26-alpine AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY *.go ./
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /solidarytech .
FROM alpine:3.23
RUN apk add --no-cache ca-certificates && adduser -D -u 10001 solidary
COPY --from=build /solidarytech /usr/local/bin/solidarytech
USER 10001
EXPOSE 8082
ENTRYPOINT ["/usr/local/bin/solidarytech"]
