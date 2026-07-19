import random

def guess_the_number():
    secret_number = random.randint(1, 20)
    attempts = 0
    max_attempts = 5

    print("¡Bienvenido al juego Adivina el Número!")
    print("Estoy pensando en un número entre 1 y 20.")
    print(f"Tienes {max_attempts} intentos para adivinarlo.")

    while attempts < max_attempts:
        try:
            guess = int(input("Introduce tu adivinanza: "))
            attempts += 1

            if guess < secret_number:
                print("Demasiado bajo. Intenta de nuevo.")
            elif guess > secret_number:
                print("Demasiado alto. Intenta de nuevo.")
            else:
                print(f"¡Felicidades! ¡Adivinaste el número en {attempts} intentos!")
                return
        except ValueError:
            print("Entrada inválida. Por favor, introduce un número entero.")

    print(f"¡Oh no! Te quedaste sin intentos. El número secreto era {secret_number}.")

if __name__ == "__main__":
    guess_the_number()
