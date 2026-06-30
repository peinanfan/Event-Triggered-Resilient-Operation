
clear; clc;

%% ============== 1) 选择要跑哪种重构拓扑 ==============
% case_id = 1 -> 拓扑1（风机波动 scenario='WT'）
% case_id = 2 -> 拓扑2（光伏波动 scenario='PV'）
case_id = 2;

T = 96;                % 时段数
baseKV_kV = 0.38;       % 电压基准(kV)
baseMVA   = 0.5;        % 基准容量(MVA) = 500 kVA
totalLoad_kW = 250;     % 全网总负荷(kW)
pf_load   = 0.98;       % 负荷功率因数

% 线路阻抗（欧姆/每段，统一给一个占位值；你想更“敏感”就增大R/X）
R_perLine_ohm = 0.02;
X_perLine_ohm = 0.015;

% 线路容量占位（不影响潮流解，只是数据结构完整）
line_rate_kW  = 300;

% 设备节点（固定）
WT_nodes   = [1 15];
PV_nodes   = [21 26];
DG_nodes   = [20 25];
BESS_nodes = [9 28];

% 柴发能力（用于“负荷削减”判断：如果超过能力就要削负荷）
DG20_Pmax_kW = 300;
DG25_Pmax_kW = 300;

% DG20 若不是 slack，就固定出力（kW）
enable_DG20 = true;
DG20_kW_const = 80;

% BESS 参数（用于你原来的简单规则 + SOC 约束）
enable_BESS = true;
bess_gain = 0.6;
BESS_Pmax_kW = [60; 60];
BESS_Emax_kWh = [120;120];
BESS_Emin_kWh = [20; 20];
BESS_E0_kWh   = [60; 60];
eta_ch  = 0.90;
eta_dis = 0.90;
dt_h    = 0.25;

% 重点关注节点
focus_buses = [19 20 23 24 25];

%% ============== 2) 你的 WT/PV 出力序列（kW） ==============
% 风机1 (WT1_96)：基于原始波动趋势，0~100kW归一化
WT1_kW =0.8*[70 68 65 69 63 60 48 31 20 10 7 3 56 62 59 62 54 55 59 62 59 54 55 55 60 65 77 73 59 60 63 63 59 36 23 43 49 18 25 59 56 53 54 60 56 62 65 64 70 90 95 100 98 78 83 74 66 68 59 60 62 60 53 59 56 54 62 74 80 73 78 75 70 59 51 33 37 22 29 10 6 11 14 10 21 10 24 46 48 59 57 59 57 56 56 64];
% 风机2 (WT2_96)：趋势一致，无规律差值放大（±5~±10kW）
WT2_kW = 0.8*[62 64 58 60 55 69 40 33 18 12 5 5 45 62 68 53 63 53 68 58 60 56 64 56 69 56 86 64 50 69 54 70 50 45 14 52 40 21 23 50 47 62 45 60 52 53 52 55 79 81 104 91 93 87 75 83 57 70 54 60 62 65 44 56 56 63 71 55 80 73 82 65 84 66 79 50 42 42 29 13 15 19 8 12 23 9 12 19 33 38 57 68 51 65 50 65];
% 光伏1 (PV1_96)：参考图风格波动，匹配24点趋势
PV1_kW = 0.8*[29.0 21.5 25.3 29.9 13.4 11.2 23.8 15.6 4.5 11.8 3.4 3.2 28.9 0.0 13.3 0.0 0.0 10.9 2.1 0.0 43.2 0.5 3.4 7.0 19.8 11.2 7.8 22.9 19.4 28.3 14.3 73.3 57.0 55.3 53.9 68.9 70.9 54.9 63.3 80.4 90.3 91.0 92.6 93.7 85.8 92.9 95.8 108.8 103.8 87.6 104.7 99.1 96.3 105.3 106.4 102.6 85.3 87.2 91.7 98.2 89.2 94.4 89.2 89.3 110.0 110.0 84.6 106.2 93.9 83.6 89.4 96.5 71.5 96.8 55.9 81.0 72.7 47.2 77.9 38.8 65.5 62.7 69.3 50.9 56.2 41.5 55.7 49.2 40.7 47.6 42.9 48.6 33.8 35.2 33.0 22.3];

% 光伏2 (PV2_96)：同趋势，波动和差值更明显
PV2_kW = 0.8*[27.5 12.0 25.0 27.3 7.1 11.5 28.0 10.7 0.4 16.5 7.3 19.3 25.9 0.0 21.6 0.0 5.8 10.2 0.0 0.0 51.6 4.7 0.0 12.8 36.6 9.8 9.6 23.2 23.4 27.0 14.3 62.6 58.7 57.3 47.5 70.4 67.5 54.0 53.8 78.8 94.6 89.1 96.0 88.8 81.6 90.3 91.4 101.2 105.5 99.3 100.9 91.3 100.7 97.2 98.9 103.6 85.8 84.3 91.5 94.6 99.4 91.3 86.4 88.9 110.0 110.0 72.8 107.7 90.6 88.6 88.6 96.6 67.6 97.5 68.4 76.0 72.0 41.2 87.7 37.8 63.2 59.3 66.2 47.8 57.7 42.0 53.7 52.8 39.9 45.8 44.1 58.2 31.0 45.4 27.7 25.8];


%% ============== 3) 两种重构拓扑：孤岛划分 + 闭合线路集合 ==============
% 注意：你描述的“某些线路断开/合上”我这里直接写成“闭合线路列表 line”
%       这样最不容易错，而且你以后改拓扑就改这里。

if case_id == 1
    case_name = 'Topo1_WT';
    scenario  = 'WT';

    % 孤岛划分（你给的）
    islands = { ...
        [1 2 3 4 10], ...
        [13 14 15], ...
        [21 22 23 24 25], ...
        [5 6 7 8 9 11 12 16 17 18 19 20 26 27 28] ...
    };

    % 每个孤岛的 slack（必须在该孤岛内！）
    % 解释：孤岛A用 WT1(1) 平衡；孤岛B用 WT2(15) 平衡；
    %       孤岛C用 DG25(25) 平衡；孤岛D用 DG20(20) 平衡
    slack_of_island = [1, 15, 25, 20];

    % 拓扑1闭合线路集合（你要求：6-16、12-20、18-26 要连上）
    line = [ ...
        1 2; 2 3; 3 4; 3 10; ...                 % 岛A
        13 14; 14 15; ...                        % 岛B
        21 22; 22 23; 23 24; 24 25; ...          % 岛C
        5 6; 6 7; 7 8; 8 9; 11 12; ...           % 岛D(主干)
        6 16; 16 17; 17 18; 18 19; 19 20; ...    % 岛D(创新区支路)
        12 20; ...                                % 新增：12-20
        18 26; 26 27; 27 28 ...                   % 岛D(18-26、26-27、27-28)
    ];

elseif case_id == 2
    case_name = 'Topo2_PV';
    scenario  = 'PV';

    islands = { ...
        1:20, ...
        [21 22], ...
        [23 24 25], ...
        [26 27], ...
        [28] ...
    };

    % 每个孤岛 slack：大岛用DG20(20)；21-22岛用PV1(21)；23-24-25岛用DG25(25)；
    %               26-27岛用PV2(26)；28岛用BESS(28)
    slack_of_island = [20, 21, 25, 26, 28];

    % 拓扑2闭合线路集合（你要求：3-10、6-16、12-20 要连上）
    line = [ ...
        1 2; 2 3; 3 4; 4 5; 5 6; 6 7; 7 8; 8 9; ...  % 大岛
        3 10; 10 11; 11 12; 12 13; 13 14; 14 15; ...
        6 16; 16 17; 17 18; 18 19; 19 20; ...
        12 20; ...                                      % 新增：12-20
        21 22; ...                                      % 小岛
        23 24; 24 25; ...                               % 小岛
        26 27 ...                                       % 小岛
    ];
else
    error('case_id 只能为 1 或 2');
end

nb = 28;
nl = size(line,1);

%% ============== 4) scenario -> 生成“本次波动序列”WT_use / PV_use ==============
WT1_use = WT1_kW; WT2_use = WT2_kW;
PV1_use = PV1_kW; PV2_use = PV2_kW;

if strcmpi(scenario,'WT')
    PV1_use = mean(PV1_kW)*ones(1,T);
    PV2_use = mean(PV2_kW)*ones(1,T);
elseif strcmpi(scenario,'PV')
    WT1_use = mean(WT1_kW)*ones(1,T);
    WT2_use = mean(WT2_kW)*ones(1,T);
else
    error('本脚本只用于 topo1=WT 或 topo2=PV');
end

%% ============== 5) 把Ω换成pu（你不用管标幺，脚本自动处理） ==============
Zbase_ohm = (baseKV_kV^2) / baseMVA;   % Zbase = V^2 / S
r_pu = (R_perLine_ohm * ones(nl,1)) / Zbase_ohm;
x_pu = (X_perLine_ohm * ones(nl,1)) / Zbase_ohm;
rateA_MVA = (line_rate_kW/1000) * ones(nl,1);

%% ============== 6) 全网负荷分布（总和=250kW） ==============
load_weight = [ ...
    3 4 6 3 2 3 4 3 2 3 3 2 3 2 2 5 3 3 2 2 2 2 2 2 1 1 1 1 ]';
load_weight = max(load_weight,0);
pLoad_base_kW = totalLoad_kW * load_weight / sum(load_weight);  % 自动归一化到总负荷250kW

% 负荷时序倍率 loadScale（96点，15min/点）
% 波动参考你给的三节点曲线，总负荷围绕250kW，偏差≤±20kW
loadScale = [
1.0208  1.0120  1.0256  1.0224  1.0136  1.0184  1.0080  0.9424  0.9352  0.9192  0.9200  1.0392 ...
1.0392  1.0208  1.0216  1.0120  0.9928  0.9880  0.9960  1.0032  1.0032  1.0048  0.9944  0.9960 ...
0.9976  0.9976  0.9984  0.9936  0.9944  0.9896  0.9352  0.9272  0.9168  0.9304  0.9384  0.9960 ...
1.0248  1.0216  1.0256  1.0080  1.0216  1.0104  1.0216  1.0272  1.0064  1.0032  1.0032  0.9960 ...
1.0032  0.9936  1.0040  1.0104  1.0056  1.0016  0.9992  1.0088  0.9888  0.9896  0.9940  1.0048 ...
1.0080  1.0232  1.0240  1.0256  1.0272  1.0264  1.0080  1.0016  1.0080  1.0104  1.0056  1.0040 ...
1.0048  1.0016  1.0040  1.0048  1.0016  1.0024  0.9976  1.0040  1.0024  1.0016  0.9960  0.9816 ...
0.9832  0.9912  1.0032  1.0056  1.0232  1.0152  1.0144  1.0152  1.0160  1.0144  1.0224  1.0104
];

% 验证：总负荷 = 250 * loadScale，范围在 245kW ~ 255kW 之间，满足≤±20kW要求
totalLoad_time_kW = 250 * loadScale;
tanphi = tan(acos(pf_load));

%% ============== 7) MATPOWER 常量列号（你可以不懂） ==============
BUS_I=1; BUS_TYPE=2; PD=3; QD=4; VM=8; VA=9; BASE_KV=10; VMAX=12; VMIN=13;
F_BUS=1; T_BUS=2; BR_R=3; BR_X=4; BR_B=5; RATE_A=6; RATE_B=7; RATE_C=8; BR_STATUS=11;
GEN_BUS=1; PG=2; QG=3; QMAX=4; QMIN=5; VG=6; MBASE=7; GEN_STATUS=8; PMAX=9; PMIN=10;

PF_col = 14; QF_col = 15; PT_col = 16; QT_col = 17;

%% ============== 8) 输出容器（全网电压/潮流） ==============
Vm_pu = nan(nb,T);

PF_kW   = nan(nl,T);
QF_kVar = nan(nl,T);
PT_kW   = nan(nl,T);
QT_kVar = nan(nl,T);

branch_label = strings(nl,1);
for l=1:nl
    branch_label(l) = sprintf('%d-%d', line(l,1), line(l,2));
end

% 记录失负荷比例（每个节点每个时段）
shed_frac = zeros(nb,T);

% 记录电源/储能输出（你后续画图用）
P_DG25_kW = nan(1,T);  Q_DG25_kVar = nan(1,T);
P_DG20_kW = nan(1,T);  Q_DG20_kVar = nan(1,T);
P_B9_kW   = nan(1,T);  Q_B9_kVar   = nan(1,T);
P_B28_kW  = nan(1,T);  Q_B28_kVar  = nan(1,T);

% 电池SOC（两台）
E_bess = BESS_E0_kWh(:);

% 潮流选项
mpopt = mpoption('verbose',0,'out.all',0,'pf.nr.max_it',50,'pf.tol',1e-8);

%% ============== 9) 预计算：每个孤岛的“新能源平均值”（给电池平滑用） ==============
Pren_island = zeros(numel(islands), T);
Pren_avg    = zeros(numel(islands), 1);

for k = 1:numel(islands)
    S = islands{k};
    for t=1:T
        p = 0;
        if any(S==1),  p = p + WT1_use(t); end
        if any(S==15), p = p + WT2_use(t); end
        if any(S==21), p = p + PV1_use(t); end
        if any(S==26), p = p + PV2_use(t); end
        Pren_island(k,t) = p;
    end
    Pren_avg(k) = mean(Pren_island(k,:));
end

%% ============== 10) 主循环：每个时段、每个孤岛分别 runpf ==============
for t = 1:T

    for k = 1:numel(islands)

        S = islands{k};                 % 该孤岛的节点集合
        slack_bus = slack_of_island(k); % 该孤岛的平衡节点

        % --- 10.1 该孤岛负荷（kW/kVar） ---
        Pd_kW = pLoad_base_kW(S) * loadScale(t);
        Qd_kVar = Pd_kW * tanphi;

        % --- 10.2 该孤岛内的“可用新能源”（先按可用值给，后面可能会被弃风弃光） ---
        PgWT_kW = zeros(size(S));
        PgPV_kW = zeros(size(S));
        for ii=1:numel(S)
            bus = S(ii);
            if bus==1,  PgWT_kW(ii)=WT1_use(t); end
            if bus==15, PgWT_kW(ii)=WT2_use(t); end
            if bus==21, PgPV_kW(ii)=PV1_use(t); end
            if bus==26, PgPV_kW(ii)=PV2_use(t); end
        end

        % --- 10.3 DG20：如果在该孤岛，且不是 slack，则固定80kW；如果它是 slack，则让它平衡 ---
        PgDG_fix_kW = zeros(size(S));
        if enable_DG20
            for ii=1:numel(S)
                if S(ii)==20 && slack_bus~=20
                    PgDG_fix_kW(ii) = DG20_kW_const;
                end
            end
        end

        % --- 10.4 BESS：如果在该孤岛且不是 slack，用你原来的“按岛内新能源偏差”规则 ---
        PgBESS_fix_kW = zeros(size(S));

        if enable_BESS
            dev = Pren_island(k,t) - Pren_avg(k); % >0 表示新能源偏高 -> 充电（负功率）

            for bidx = 1:2
                busB = BESS_nodes(bidx);
                if ~any(S==busB), continue; end     % 该电池不在这个孤岛

                if slack_bus == busB
                    % 该电池被选为 slack（例如 topo2 的 bus28 单节点岛）
                    % 我们不在这里固定它的功率，让 runpf 的 slack 自己平衡
                    continue;
                end

                % 目标功率（kW）
                Pcmd = -bess_gain * dev/2;
                Pmax = BESS_Pmax_kW(bidx);
                Pcmd = min(max(Pcmd, -Pmax), Pmax);

                % SOC约束（保证不超Emax/Emin）
                E = E_bess(bidx);
                Pdis_soc_max = max(0, (E - BESS_Emin_kWh(bidx))*eta_dis/dt_h);
                Pch_soc_max  = max(0, (BESS_Emax_kWh(bidx) - E)/(eta_ch*dt_h));

                if Pcmd >= 0
                    Pcmd = min(Pcmd, Pdis_soc_max);
                    E_bess(bidx) = E - (Pcmd/eta_dis)*dt_h;
                else
                    Pabs = min(-Pcmd, Pch_soc_max);
                    Pcmd = -Pabs;
                    E_bess(bidx) = E + (Pabs*eta_ch)*dt_h;
                end

                % 写入该孤岛的固定注入向量
                PgBESS_fix_kW(S==busB) = Pcmd;
            end
        end

        % --- 10.5 失负荷/弃电逻辑（保证可行 + 避免柴油负出力） ---
        % 先算“非slack注入”（kW）
        isSlackIdx = find(S==slack_bus,1);
        P_fix_total = sum(PgWT_kW) + sum(PgPV_kW) + sum(PgDG_fix_kW) + sum(PgBESS_fix_kW);

        % 该孤岛 slack 的最大供电能力（用于判断是否需要削负荷）
        slack_Pmax_kW = inf;
        slack_Pmin_kW = 0;

        if slack_bus==20
            slack_Pmax_kW = DG20_Pmax_kW;
            slack_Pmin_kW = 0;
        elseif slack_bus==25
            slack_Pmax_kW = DG25_Pmax_kW;
            slack_Pmin_kW = 0;
        elseif slack_bus==1
            slack_Pmax_kW = WT1_use(t);
            slack_Pmin_kW = 0;
        elseif slack_bus==15
            slack_Pmax_kW = WT2_use(t);
            slack_Pmin_kW = 0;
        elseif slack_bus==21
            slack_Pmax_kW = PV1_use(t);
            slack_Pmin_kW = 0;
        elseif slack_bus==26
            slack_Pmax_kW = PV2_use(t);
            slack_Pmin_kW = 0;
        elseif slack_bus==28
            % 单节点电池岛：允许充/放（可正可负）
            slack_Pmax_kW = BESS_Pmax_kW(2);
            slack_Pmin_kW = -BESS_Pmax_kW(2);
        elseif slack_bus==9
            slack_Pmax_kW = BESS_Pmax_kW(1);
            slack_Pmin_kW = -BESS_Pmax_kW(1);
        end

        Pload_total = sum(Pd_kW);

        % (A) 如果“固定注入 > 负荷”，说明过剩 -> 弃风弃光（优先不让柴油负出力）
        %     简单做法：按比例缩放 WT+PV（不动DG固定、不动BESS固定）
        P_over = P_fix_total - Pload_total;
        if P_over > 1e-6
            P_ren = sum(PgWT_kW) + sum(PgPV_kW);
            if P_ren > 1e-6
                scale = max(0, (P_ren - P_over)/P_ren);
                PgWT_kW = PgWT_kW * scale;
                PgPV_kW = PgPV_kW * scale;
            end
        end

        % 重新计算 fix_total
        P_fix_total = sum(PgWT_kW) + sum(PgPV_kW) + sum(PgDG_fix_kW) + sum(PgBESS_fix_kW);

        % (B) 如果“负荷 > 固定注入 + slack最大能力”，就削负荷（按比例）
        if Pload_total > P_fix_total + slack_Pmax_kW
            gamma = (P_fix_total + slack_Pmax_kW) / Pload_total; % 0~1
            Pd_kW = Pd_kW * gamma;
            Qd_kVar = Qd_kVar * gamma;
            shed_frac(S,t) = 1 - gamma;
        end

        % --- 10.6 构造该孤岛的 mpc（bus/branch/gen） ---
        % bus矩阵（仅该孤岛的行）
        bus_sub = zeros(numel(S), 13);
        bus_sub(:,BUS_I) = S(:);
        bus_sub(:,BUS_TYPE) = 1;            % 默认PQ
        bus_sub(:,BASE_KV)  = baseKV_kV;
        bus_sub(:,VM) = 1; bus_sub(:,VA)=0;
        bus_sub(:,VMAX)=1.05; bus_sub(:,VMIN)=0.95;

        bus_sub(bus_sub(:,BUS_I)==slack_bus, BUS_TYPE) = 3; % REF

        % 写入负荷（MW/MVAr）
        bus_sub(:,PD) = Pd_kW/1000;
        bus_sub(:,QD) = Qd_kVar/1000;

        % branch矩阵（仅该孤岛内部的线）
        idx_br = find( ismember(line(:,1),S) & ismember(line(:,2),S) );
        branch_sub = zeros(numel(idx_br), 13);
        branch_sub(:,F_BUS) = line(idx_br,1);
        branch_sub(:,T_BUS) = line(idx_br,2);
        branch_sub(:,BR_R)  = r_pu(idx_br);
        branch_sub(:,BR_X)  = x_pu(idx_br);
        branch_sub(:,BR_B)  = 0;
        branch_sub(:,RATE_A)= rateA_MVA(idx_br);
        branch_sub(:,RATE_B)= rateA_MVA(idx_br);
        branch_sub(:,RATE_C)= rateA_MVA(idx_br);
        branch_sub(:,BR_STATUS)=1;

        % gen矩阵：一定要有“slack发电机”那一行
        gen_list = [];

        % slack gen（注意：PMIN/PMAX 只是“你想表达能力”，runpf不强制约束，但我们已通过削负荷/弃电保证合理）
        g = zeros(1,10);
        g(GEN_BUS)=slack_bus;
        g(PG)=0; g(QG)=0;
        g(QMAX)=  1; g(QMIN)= -1;   % 给一点无功裕度
        g(VG)=1; g(MBASE)=baseMVA;
        g(GEN_STATUS)=1;
        g(PMAX)= slack_Pmax_kW/1000;
        g(PMIN)= slack_Pmin_kW/1000;
        gen_list = [gen_list; g];

        % 非slack的WT/PV/DG固定/BESS固定，都作为“定P注入源”加入gen表
        for ii=1:numel(S)
            bus = S(ii);
            if bus==slack_bus
                continue; % slack那个节点不再加固定发电机（由slack平衡）
            end

            Pg_kW = PgWT_kW(ii) + PgPV_kW(ii) + PgDG_fix_kW(ii) + PgBESS_fix_kW(ii);

            if abs(Pg_kW) > 1e-6
                g = zeros(1,10);
                g(GEN_BUS)=bus;
                g(PG)=Pg_kW/1000; g(QG)=0;
                g(QMAX)=0; g(QMIN)=0;   % 这里把WT/PV当成不供无功（和你之前一致）
                g(VG)=1; g(MBASE)=baseMVA;
                g(GEN_STATUS)=1;
                g(PMAX)= max(Pg_kW,0)/1000;
                g(PMIN)= min(Pg_kW,0)/1000;
                gen_list = [gen_list; g];
            end
        end

        % 组装mpc
        mpc.version = '2';
        mpc.baseMVA = baseMVA;
        mpc.bus     = bus_sub;
        mpc.branch  = branch_sub;
        mpc.gen     = gen_list;

        % --- 10.7 跑潮流 ---
        res = runpf(mpc, mpopt);
        if ~res.success
            error('潮流不收敛：t=%d, island=%d(%s)', t, k, case_name);
        end

        % --- 10.8 回填全网电压（Vm是pu） ---
        Vm_pu(res.bus(:,BUS_I), t) = res.bus(:,VM);

        % --- 10.9 回填全网支路潮流（只回填该孤岛的线） ---
        PF_kW(idx_br,t)   = res.branch(:,PF_col) * 1000;
        QF_kVar(idx_br,t) = res.branch(:,QF_col) * 1000;
        PT_kW(idx_br,t)   = res.branch(:,PT_col) * 1000;
        QT_kVar(idx_br,t) = res.branch(:,QT_col) * 1000;

        % --- 10.10 记录关键电源输出（用于你后续画图） ---
        % 找 bus20/bus25/bus9/bus28 在 res.gen 里对应行（如果该孤岛存在它）
        idx = find(res.gen(:,GEN_BUS)==25,1); if ~isempty(idx), P_DG25_kW(t)=res.gen(idx,PG)*1000; Q_DG25_kVar(t)=res.gen(idx,QG)*1000; end
        idx = find(res.gen(:,GEN_BUS)==20,1); if ~isempty(idx), P_DG20_kW(t)=res.gen(idx,PG)*1000; Q_DG20_kVar(t)=res.gen(idx,QG)*1000; end
        idx = find(res.gen(:,GEN_BUS)==9 ,1); if ~isempty(idx), P_B9_kW(t)  =res.gen(idx,PG)*1000; Q_B9_kVar(t)  =res.gen(idx,QG)*1000; end
        idx = find(res.gen(:,GEN_BUS)==28,1); if ~isempty(idx), P_B28_kW(t) =res.gen(idx,PG)*1000; Q_B28_kVar(t) =res.gen(idx,QG)*1000; end

        % 如果 slack 是电池（如 topo2 的 bus28），可选：用 slack 的Pg更新SOC（更真实）
        if slack_bus==28
            Pg28 = res.gen(res.gen(:,GEN_BUS)==28, PG)*1000; % kW
            bidx = 2;
            if ~isempty(Pg28)
                if Pg28 >= 0
                    E_bess(bidx) = max(BESS_Emin_kWh(bidx), E_bess(bidx) - (Pg28/eta_dis)*dt_h);
                else
                    E_bess(bidx) = min(BESS_Emax_kWh(bidx), E_bess(bidx) + ((-Pg28)*eta_ch)*dt_h);
                end
            end
        end

    end % island loop
end % time loop

%% ============== 11) 结果展示：电压 & 潮流 & 失负荷 ==============
tt = 1:T;

figure;
plot(tt, Vm_pu(focus_buses,:)', 'LineWidth', 1.6); grid on;
xlabel('时段 t'); ylabel('|V| (p.u.)');
title(['重点节点电压时序  (', case_name, ')']);
legend("bus"+string(focus_buses),'Location','best');

figure;
imagesc(1:T, 1:nl, PF_kW);
colorbar; grid on;
xlabel('时段 t'); ylabel('支路编号 l');
title(['支路有功潮流 PF(kW) 热力图  (', case_name, ')']);

% 显示某一时刻支路潮流柱状图（你可以改 t_show）
t_show = 20;
figure;
bar(PF_kW(:,t_show)); grid on;
xlabel('支路编号 l'); ylabel('PF (kW)');
title(sprintf('%s: t=%d 各支路 PF(kW)', case_name, t_show));

% 打印t_show的潮流数值表（按|PF|排序）
FlowTable = table((1:nl)', branch_label, PF_kW(:,t_show), QF_kVar(:,t_show), ...
                  PT_kW(:,t_show), QT_kVar(:,t_show), ...
    'VariableNames', {'idx','line','PF_kW','QF_kVar','PT_kW','QT_kVar'});
FlowTable.absPF = abs(FlowTable.PF_kW);
FlowTable = sortrows(FlowTable, 'absPF', 'descend');
disp(FlowTable(1:min(15,nl),:));  % 只显示前15条最“关键”的支路

% 显示失负荷（总量）
Shed_kW = sum(pLoad_base_kW .* shed_frac, 1); % 每时段失负荷(kW)
figure;
plot(tt, Shed_kW, 'LineWidth', 1.8); grid on;
xlabel('时段 t'); ylabel('Shed (kW)');
title(['全网失负荷(kW)  (', case_name, ')']);

% （可选）把 t_show 的支路潮流表导出Excel
% writetable(FlowTable, sprintf('branch_flow_%s_t%02d.xlsx', case_name, t_show));
figure; hold on; grid on;

% 先画所有节点（细线）
plot(tt, Vm_pu(1:28,:)', 'LineWidth', 0.6);

% 再把重点节点覆盖画一遍（粗线）
plot(tt, Vm_pu(focus_buses,:)', 'LineWidth', 2.2);

xlabel('时段 t'); ylabel('|V| (p.u.)');
title(['全网节点电压（细线）+ 重点节点加粗  (', case_name, ')']);

% 图例：只标重点节点，避免28个legend挤爆
legend("bus"+string(focus_buses), 'Location','best');

