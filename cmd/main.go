package main

import (
	"log"
	"net/http"
	"os"

	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	"github.com/joho/godotenv"
	"github.com/moncef-an/Tafaron/internal/database"
	"github.com/moncef-an/Tafaron/internal/redis"
)

func main() {
	app := chi.NewRouter()
	if err := godotenv.Load(); err != nil {
		log.Println("could not load .env file")
	}
	dsn := os.Getenv("MYSQL_DSN")
	password := os.Getenv("REDIS_PASSWORD")
	addr := os.Getenv("REDIS_ADDR")

	if err := database.Connect(dsn);err!= nil {
		log.Fatal(err)
	}
	if err := redis.Connect(addr,password);err != nil {
		log.Fatal(err)
	}

	app.Use(middleware.Logger)
	app.Get("/", func(w http.ResponseWriter, r *http.Request) {
        w.Write([]byte("Hello World!"))
    })
    http.ListenAndServe(":3000", app)
}
