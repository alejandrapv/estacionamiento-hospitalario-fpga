// ============================================================================
// temporizador_30s.v
// Cuenta regresiva de la reserva de un cajón.
//   - cargar : pulso que pone el contador en SEGUNDOS (cuando se aparta).
//   - contar : mientras vale 1, descuenta un segundo en cada tick_1s.
//              (vale 1 solo cuando el cajón está APARTADO; si el auto llega,
//               la cuenta se pausa).
//   - agotado: vale 1 cuando el contador llegó a 0 -> el cajón se libera.
// SEGUNDOS máximo: 63 (6 bits).
// ============================================================================
module temporizador_30s #(
    parameter SEGUNDOS = 30
)(
    input  wire       clk,
    input  wire       reset,
    input  wire       tick_1s,    // pulso de 1 ciclo cada segundo
    input  wire       cargar,     // pulso: inicia la cuenta en SEGUNDOS
    input  wire       contar,     // 1 = descontando
    output reg  [5:0] restante,   // segundos que faltan
    output wire       agotado     // 1 = se acabó el tiempo
);

    assign agotado = (restante == 6'd0);

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            restante <= 6'd0;
        end
        else begin
            if (cargar)
                restante <= SEGUNDOS;
            else if (contar && tick_1s && (restante != 6'd0))
                restante <= restante - 1'b1;
        end
    end

endmodule
