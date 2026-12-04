FROM golang:1.27.1 AS build

WORKDIR /src

COPY go.mod go.sum ./
RUN go mod download

COPY . .

RUN CGO_ENABLED=0 GOOS=linux go build \
    -trimpath \
    -ldflags="-s -w" \
    -o /app .

# Runtime stage
FROM gcr.io/distroless/static-debian13:nonroot

COPY --from=build /app /app

USER 65532:65532

ENV PORT=8080
EXPOSE 8080

ENTRYPOINT ["/app"]