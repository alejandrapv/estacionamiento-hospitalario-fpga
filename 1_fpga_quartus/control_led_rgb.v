
module control_led_rgb #(
    parameter ANODO_COMUN          = 0,
    parameter EXCLUSIVO_AMBULANCIA = 0
)(
    input  wire [2:0] estado,
    input  wire       parpadeo_lento,    
    input  wire       parpadeo_rapido,   
    output wire       r,
    output wire       g,
    output wire       b
);

    localparam DISPONIBLE  = 3'd0;
    localparam RESERVADO   = 3'd1;
    localparam VERIFICANDO = 3'd2;
    localparam OCUPADO     = 3'd3;
    localparam ALERTA      = 3'd4;

    reg [2:0] rgb;   

    always @(*) begin
        case (estado)
            DISPONIBLE:  rgb = EXCLUSIVO_AMBULANCIA ? 3'b001 : 3'b010;   
            RESERVADO:   rgb = 3'b110;                                   
            VERIFICANDO: rgb = parpadeo_lento  ? 3'b110 : 3'b000;       
            OCUPADO:     rgb = 3'b100;                                   
            ALERTA:      rgb = parpadeo_rapido ? 3'b100 : 3'b000;       
            default:     rgb = 3'b000;
        endcase
    end

    assign {r, g, b} = ANODO_COMUN ? ~rgb : rgb;

endmodule
