
module contador_bidireccional (
    input wire clk,
    input wire reset,
    input wire entrada,
    input wire salida,
    output reg [3:0] ocupados,
    output wire [3:0] disponibles,
    output wire lleno
);

   
    parameter CAPACIDAD = 8;

    assign disponibles = CAPACIDAD - ocupados;

    assign lleno = (ocupados == CAPACIDAD);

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
