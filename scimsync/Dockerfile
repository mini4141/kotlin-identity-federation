FROM golang:1.23.12-alpine AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /scimsync .

FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=build /scimsync /scimsync
ENTRYPOINT ["/scimsync"]
CMD ["push"]
