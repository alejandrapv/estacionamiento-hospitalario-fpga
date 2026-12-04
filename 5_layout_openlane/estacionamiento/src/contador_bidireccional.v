// ============================================================================
// contador_bidireccional.v  (tu módulo, sin cambios en la lógica)
//
// IMPORTANTE: "entrada" y "salida" deben ser PULSOS de 1 ciclo.
// Si les conectas directo el sensor, mientras el auto esté frente al sensor
// contaría 50 millones de veces por segundo. En sistema_principal.v se le
// conectan los pulsos "llego" que genera sensor_cajon.v.
// La capacidad se ajusta desde sistema_principal con #(.CAPACIDAD(...)).
// ============================================================================
module contador_bidireccional (
    input wire clk,
    input wire reset,
    input wire entrada,
    input wire salida,
    output reg [3:0] ocupados,
    output wire [3:0] disponibles,
    output wire lleno
);

    // Capacidad de la maqueta: 8 lugares
    parameter CAPACIDAD = 8;

    // Calcular los lugares disponibles
    assign disponibles = CAPACIDAD - ocupados;

    // Indicar cuando está lleno
    assign lleno = (ocupados == CAPACIDAD);

    // Contador bidireccional
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            ocupados <= 4'd0;
        end
        else begin
            if (entrada && !salida) begin
                if (ocupados < CAPACIDAD)
                    ocupados <= ocupados + 1'b1;
            end
            else if (salida && !entrada) begin
                if (ocupados > 0)
                    ocupados <= ocupados - 1'b1;
            end
        end
    end

endmodule
