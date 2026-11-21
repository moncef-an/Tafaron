-include .env
export

DB_URL ?= mysql://$(MYSQL_USER):$(MYSQL_PASSWORD)@tcp(localhost:$(MYSQL_PORT))/$(MYSQL_DATABASE)

.PHONY: migrate-up migrate-down migrate-version sqlc-generate run test

migrate-up:
	goose -dir migration mysql "$(DB_URL)" up

migrate-down:
	goose -dir migration mysql "$(DB_URL)" down

migrate-version:
	goose -dir migration mysql "$(DB_URL)" version

sqlc-generate:
	sqlc generate

run:
	go run ./cmd/server

test:
	go test -race ./...
