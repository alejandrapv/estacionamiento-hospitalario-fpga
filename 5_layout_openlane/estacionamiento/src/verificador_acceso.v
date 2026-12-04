// ============================================================================
// verificador_acceso.v
// Compara la identificación que llega de un cajón (tag RFID leído por el ESP32,
// o el botón "Ya llegué" de la app) contra la reserva vigente de ese cajón.
//
//   acceso_ok[k]  = el ID coincide con el titular de la reserva,
//                   o es una ambulancia (prioridad).
//   acceso_mal[k] = el ID no coincide -> estado_cajon lo pasa a ALERTA
//                   (solo si en ese momento está verificando un auto).
//
// El ID 00 nunca es válido (significa "nadie").
// ============================================================================
module verificador_acceso #(
    parameter       N             = 4,
    parameter [7:0] ID_AMBULANCIA = 8'hFF
)(
    input  wire           clk,
    input  wire           reset,
    input  wire           verificar,      // pulso: llegó una identificación
    input  wire [2:0]     cajon,          // 0 .. N-1
    input  wire [7:0]     id_detectado,
    input  wire [8*N-1:0] ids_reserva,
    output reg  [N-1:0]   acceso_ok,      // pulsos
    output reg  [N-1:0]   acceso_mal,     // pulsos
    output reg  [7:0]     id_verificado   // ID que acompaña a los pulsos
);

    integer k;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            acceso_ok     <= {N{1'b0}};
            acceso_mal    <= {N{1'b0}};
            id_verificado <= 8'h00;
        end
        else begin
            acceso_ok  <= {N{1'b0}};
            acceso_mal <= {N{1'b0}};

            if (verificar) begin
                id_verificado <= id_detectado;
                for (k = 0; k < N; k = k + 1) begin
                    if (cajon == k) begin
                        if ((id_detectado != 8'h00) &&
                            ((id_detectado == ids_reserva[8*k +: 8]) ||
                             (id_detectado == ID_AMBULANCIA)))
                            acceso_ok[k]  <= 1'b1;
                        else
                            acceso_mal[k] <= 1'b1;
                    end
                end
            end
        end
    end

endmodule
