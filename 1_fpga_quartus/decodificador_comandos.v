
module decodificador_comandos (
    input  wire       clk,
    input  wire       reset,
    input  wire [7:0] rx_dato,
    input  wire       rx_valido,
    output reg        cmd_valido,   
    output reg  [2:0] cmd_tipo,
    output reg  [2:0] cmd_cajon,     
    output reg  [7:0] cmd_id
);

  
    localparam CMD_RESERVAR  = 3'd0;
    localparam CMD_CANCELAR  = 3'd1;
    localparam CMD_VERIFICAR = 3'd2;
    localparam CMD_ATENDER   = 3'd3;
    localparam CMD_ESTADO    = 3'd4;

    localparam P_LETRA   = 3'd0;
    localparam P_CAJON   = 3'd1;
    localparam P_ID_ALTO = 3'd2;
    localparam P_ID_BAJO = 3'd3;
    localparam P_FIN     = 3'd4;

    reg [2:0] paso;
    reg [2:0] tipo_tmp;
    reg [2:0] cajon_tmp;
    reg [7:0] id_tmp;


    function [4:0] hex_a_bin;
        input [7:0] c;
        begin
            if ((c >= "0") && (c <= "9"))
                hex_a_bin = {1'b1, c[3:0]};
            else if ((c >= "A") && (c <= "F"))
                hex_a_bin = {1'b1, c[3:0] + 4'd9};
            else if ((c >= "a") && (c <= "f"))
                hex_a_bin = {1'b1, c[3:0] + 4'd9};
            else
                hex_a_bin = 5'b0_0000;
        end
    endfunction

    wire [4:0] hx = hex_a_bin(rx_dato);

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            paso       <= P_LETRA;
            tipo_tmp   <= 3'd0;
            cajon_tmp  <= 3'd0;
            id_tmp     <= 8'h00;
            cmd_valido <= 1'b0;
            cmd_tipo   <= 3'd0;
            cmd_cajon  <= 3'd0;
            cmd_id     <= 8'h00;
        end
        else begin
            cmd_valido <= 1'b0;

            if (rx_valido && (rx_dato != 8'h0D)) begin   
                case (paso)
                    P_LETRA: begin
                        id_tmp    <= 8'h00;
                        cajon_tmp <= 3'd0;
                        case (rx_dato)
                            "R": begin tipo_tmp <= CMD_RESERVAR;  paso <= P_CAJON; end
                            "C": begin tipo_tmp <= CMD_CANCELAR;  paso <= P_CAJON; end
                            "V": begin tipo_tmp <= CMD_VERIFICAR; paso <= P_CAJON; end
                            "K": begin tipo_tmp <= CMD_ATENDER;   paso <= P_CAJON; end
                            "S": begin tipo_tmp <= CMD_ESTADO;    paso <= P_FIN;   end
                            default: paso <= P_LETRA;           
                        endcase
                    end

                    P_CAJON: begin
                        if ((rx_dato >= "1") && (rx_dato <= "8")) begin
                            cajon_tmp <= rx_dato[2:0] - 3'd1;   
                            if (tipo_tmp == CMD_ATENDER)
                                paso <= P_FIN;
                            else
                                paso <= P_ID_ALTO;
                        end
                        else
                            paso <= P_LETRA;
                    end

                    P_ID_ALTO: begin
                        if (hx[4]) begin
                            id_tmp[7:4] <= hx[3:0];
                            paso        <= P_ID_BAJO;
                        end
                        else
                            paso <= P_LETRA;
                    end

                    P_ID_BAJO: begin
                        if (hx[4]) begin
                            id_tmp[3:0] <= hx[3:0];
                            paso        <= P_FIN;
                        end
                        else
                            paso <= P_LETRA;
                    end

                    P_FIN: begin
                        if (rx_dato == 8'h0A) begin            
                            cmd_valido <= 1'b1;
                            cmd_tipo   <= tipo_tmp;
                            cmd_cajon  <= cajon_tmp;
                            cmd_id     <= id_tmp;
                        end
                        paso <= P_LETRA;
                    end

                    default: paso <= P_LETRA;
                endcase
            end
        end
    end

endmodule
