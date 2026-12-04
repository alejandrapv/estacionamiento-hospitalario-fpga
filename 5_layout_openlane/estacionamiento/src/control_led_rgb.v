// ============================================================================
// control_led_rgb.v
// Convierte el estado del cajón en el color del LED RGB.
//
//   DISPONIBLE  -> VERDE  (AZUL si es el cajón exclusivo de ambulancias)
//   RESERVADO   -> AMARILLO (rojo + verde)
//   VERIFICANDO -> AMARILLO parpadeando lento (1 Hz)
//   OCUPADO     -> ROJO
//   ALERTA      -> ROJO parpadeando rápido (4 Hz)
//
// ANODO_COMUN = 0 -> LED de cátodo común (un 1 enciende el color)
// ANODO_COMUN = 1 -> LED de ánodo común  (un 0 enciende el color)
// ============================================================================
module control_led_rgb #(
    parameter ANODO_COMUN          = 0,
    parameter EXCLUSIVO_AMBULANCIA = 0
)(
    input  wire [2:0] estado,
    input  wire       parpadeo_lento,    // señal cuadrada de ~1 Hz
    input  wire       parpadeo_rapido,   // señal cuadrada de ~4 Hz
    output wire       r,
    output wire       g,
    output wire       b
);

    localparam DISPONIBLE  = 3'd0;
    localparam RESERVADO   = 3'd1;
    localparam VERIFICANDO = 3'd2;
    localparam OCUPADO     = 3'd3;
    localparam ALERTA      = 3'd4;

    reg [2:0] rgb;   // {R, G, B}

    always @(*) begin
        case (estado)
            DISPONIBLE:  rgb = EXCLUSIVO_AMBULANCIA ? 3'b001 : 3'b010;   // azul / verde
            RESERVADO:   rgb = 3'b110;                                   // amarillo
            VERIFICANDO: rgb = parpadeo_lento  ? 3'b110 : 3'b000;        // amarillo parpadeando
            OCUPADO:     rgb = 3'b100;                                   // rojo
            ALERTA:      rgb = parpadeo_rapido ? 3'b100 : 3'b000;        // rojo parpadeando
            default:     rgb = 3'b000;
        endcase
    end

    assign {r, g, b} = ANODO_COMUN ? ~rgb : rgb;

endmodule
