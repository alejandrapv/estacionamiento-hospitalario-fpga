
module temporizador_30s #(
    parameter SEGUNDOS = 30
)(
    input  wire       clk,
    input  wire       reset,
    input  wire       tick_1s,    
    input  wire       cargar,     
    input  wire       contar,     
    output reg  [5:0] restante,  
    output wire       agotado    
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
