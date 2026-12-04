// ============================================================================
// sensor_cajon.v
// Acondiciona la señal digital de un sensor (IR tipo FC-51 / TCRT5000) o de
// un botón de la tarjeta:
//   1) La sincroniza al reloj (evita metaestabilidad).
//   2) Filtra rebotes y ruido: solo acepta un cambio si se mantiene estable
//      durante CICLOS_FILTRO ciclos (50 ms a 50 MHz por defecto).
//   3) Genera un pulso de 1 ciclo cuando el auto llega (llego) o se va (salio).
//
// Se usa para: los sensores de cada cajón, el sensor de entrada, el de salida
// y el botón KEY1.
// ============================================================================
module sensor_cajon #(
    parameter ACTIVO_BAJO   = 1,          // 1 = el sensor entrega 0 cuando detecta (FC-51, KEY)
    parameter CICLOS_FILTRO = 2_500_000   // 50 ms con reloj de 50 MHz
)(
    input  wire clk,
    input  wire reset,
    input  wire senal_cruda,   // pin físico del sensor
    output reg  presente,      // 1 = hay auto (señal ya filtrada)
    output reg  llego,         // pulso de 1 ciclo: el auto acaba de llegar
    output reg  salio          // pulso de 1 ciclo: el auto acaba de irse
);

    reg        sinc1, sinc2;
    reg [31:0] contador;

    // Detección normalizada: 1 = hay algo frente al sensor
    wire deteccion = ACTIVO_BAJO ? ~sinc2 : sinc2;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            sinc1    <= ACTIVO_BAJO ? 1'b1 : 1'b0;
            sinc2    <= ACTIVO_BAJO ? 1'b1 : 1'b0;
            contador <= 32'd0;
            presente <= 1'b0;
            llego    <= 1'b0;
            salio    <= 1'b0;
        end
        else begin
            // Sincronizador de 2 flip-flops
            sinc1 <= senal_cruda;
            sinc2 <= sinc1;

            // Los pulsos duran solo 1 ciclo
            llego <= 1'b0;
            salio <= 1'b0;

            if (deteccion == presente) begin
                // No hay cambio: reinicia el filtro
                contador <= 32'd0;
            end
            else if (contador >= CICLOS_FILTRO - 1) begin
                // El cambio se mantuvo el tiempo suficiente: se acepta
                contador <= 32'd0;
                presente <= deteccion;
                if (deteccion)
                    llego <= 1'b1;
                else
                    salio <= 1'b1;
            end
            else begin
                contador <= contador + 1'b1;
            end
        end
    end

endmodule
