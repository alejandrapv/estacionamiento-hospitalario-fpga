// ============================================================================
// decodificador_7seg.v
// Displays de 7 segmentos de la DE10-Lite (activos en bajo, HEXn[7] = punto).
//
//   simbolo 0..15 -> 0 1 2 3 4 5 6 7 8 9 A b C d E F
//   16 -> apagado     17 -> r     18 -> U     19 -> o     20 -> -
// ============================================================================
module decodificador_7seg (
    input  wire [4:0] simbolo,
    output wire [7:0] hex
);

    reg [6:0] seg;   // {g, f, e, d, c, b, a}, 1 = encendido

    always @(*) begin
        case (simbolo)
            5'd0:  seg = 7'h3F;
            5'd1:  seg = 7'h06;
            5'd2:  seg = 7'h5B;
            5'd3:  seg = 7'h4F;
            5'd4:  seg = 7'h66;
            5'd5:  seg = 7'h6D;
            5'd6:  seg = 7'h7D;
            5'd7:  seg = 7'h07;
            5'd8:  seg = 7'h7F;
            5'd9:  seg = 7'h6F;
            5'd10: seg = 7'h77;   // A
            5'd11: seg = 7'h7C;   // b
            5'd12: seg = 7'h39;   // C
            5'd13: seg = 7'h5E;   // d
            5'd14: seg = 7'h79;   // E
            5'd15: seg = 7'h71;   // F
            5'd17: seg = 7'h50;   // r
            5'd18: seg = 7'h3E;   // U
            5'd19: seg = 7'h5C;   // o
            5'd20: seg = 7'h40;   // -
            default: seg = 7'h00; // apagado
        endcase
    end

    assign hex = {1'b1, ~seg};   // punto apagado, segmentos activos en bajo

endmodule
