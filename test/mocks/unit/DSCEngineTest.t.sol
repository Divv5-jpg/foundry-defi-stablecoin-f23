//SPDX-License-Identfier: MIT
pragma solidity ^0.8.18;

import {Test} from "forge-std/Test.sol";
import {DSCEngine} from "../../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../../src/DecentralizedStableCoin.sol";
import {DeployDsc} from "../../../script/DeployDSC.s.sol";
import {HelperConfig} from "../../../script/HelperConfig.s.sol";
import {ERC20Mock} from "../../mocks/ERC20Mock.sol";
import {MockV3Aggregator} from "../../mocks/MockV3Aggregator.sol";

contract DSCEngineTest is Test {
    DeployDsc deployer;
    DecentralizedStableCoin dsc;
    DSCEngine dsce;
    HelperConfig config;
    address ethUsdPriceFeed;
    address btcUsdPriceFeed;
    uint256 amountToMint = 100 ether;

    address weth;
    address wbtc;

    address public USER = makeAddr("user");
    uint256 public constant AMOUNT_COLLATERAL = 10 ether;
    uint256 public constant STARTING_ERC20_BALANCE = 10 ether;

    function setUp() public {
        deployer = new DeployDsc();
        (dsc, dsce, config) = deployer.run();
        (ethUsdPriceFeed, btcUsdPriceFeed, weth,,) = config.activeNetworkConfig();

        ERC20Mock(weth).mint(USER, STARTING_ERC20_BALANCE);
    }

    ///////////////////////
    //Constructor Tests
    ///////////////////////
    address[] public tokenAddresses;
    address[] public priceFeedAddresses;

    function testRevertsIfTokenLengthDoesntMatchPriceFeeds() public {
        tokenAddresses.push(weth);
        priceFeedAddresses.push(ethUsdPriceFeed);
        priceFeedAddresses.push(btcUsdPriceFeed); // Extra price feed

        vm.expectRevert(DSCEngine.DSCEngine__TokenAddressesAndPriceFeedsMustBeSameLength.selector);
        new DSCEngine(tokenAddresses, priceFeedAddresses, address(dsc));
    }

    ///////////////////////
    //Price Tests
    ///////////////////////
    function testGetUsdValue() public view {
        uint256 ethAmount = 15e18;
        //15e18*2000/eth= 30000e8
        uint256 expectedUsd = (ethAmount * 2000e18) / 1e18;

        uint256 actualUsd = dsce.getUsdValue(weth, ethAmount);
        assertEq(actualUsd, expectedUsd, "USD value should be 30000e8");
    }

    function testGetTokenAmountFromUsd() public view {
        uint256 usdAmount = 100 ether;

        uint256 expectedWeth = 0.05 ether;

        uint256 actualWeth = dsce.getTokenAmountFromUsd(weth, usdAmount);
        assertEq(expectedWeth, actualWeth);
    }

    //deposit collateral test

    function testRevertIfCollateralZero() public {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.depositCollateral(weth, 0);
        vm.stopPrank();
    }

    function testRevertsWithUnapprovedCollateral() public {
        ERC20Mock ranToken = new ERC20Mock("RAN", "RAN", USER, AMOUNT_COLLATERAL);
        vm.startPrank(USER);
        vm.expectRevert(DSCEngine.DSCEngine__NotAllowedToken.selector);
        dsce.depositCollateral(address(ranToken), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    modifier depositedCollateral() {
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank;
        _;
    }

    function testCanDepositCollateralAndGetAccountInfo() public depositedCollateral {
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = dsce.getAccountInformation(USER);

        uint256 expectedTotalDscMinted = 0;
        uint256 expectedDepositAmount = dsce.getTokenAmountFromUsd(weth, collateralValueInUsd);
        assertEq(totalDscMinted, expectedTotalDscMinted);
        assertEq(AMOUNT_COLLATERAL, expectedDepositAmount);
    }

    // Initialization Tests
    function testConstructorSetsCorrectValues() public view {
        // Verify initial state
        assertEq(dsce.getCollateralTokens().length, 2, "Should have 2 collateral tokens");
        assertEq(dsce.getDsc(), address(dsc), "Should set correct DSC address");
        assertEq(dsce.getCollateralTokenPriceFeed(weth), ethUsdPriceFeed, "Should set correct price feed");
    }

    function testConstructorSetsCorrectConstants() public view {
        assertEq(dsce.getLiquidationThreshold(), 50, "Should set 200% collateralization");
        assertEq(dsce.getLiquidationBonus(), 10, "Should set 10% liquidation bonus");
        assertEq(dsce.getMinHealthFactor(), 1 ether, "Should set minimum health factor to 1");
    }

    // Price Feed Tests
    function testGetUsdValueHandlesZeroAmount() public view {
        uint256 actualUsd = dsce.getUsdValue(weth, 0);
        assertEq(actualUsd, 0, "Should return 0 for zero amount");
    }

    function testGetTokenAmountFromUsdHandlesZero() public view {
        uint256 actualTokens = dsce.getTokenAmountFromUsd(weth, 0);
        assertEq(actualTokens, 0, "Should return 0 for zero USD amount");
    }

    function testGetAccountCollateralValueReturnsZeroForNoCollateral() public view {
        uint256 collateralValue = dsce.getAccountCollateralValue(USER);
        assertEq(collateralValue, 0, "Should return 0 for no collateral");
    }

    // Collateral Tests
    function testCanDepositMultipleCollaterals() public {
        vm.startPrank(USER);
        ERC20Mock(weth).mint(USER, AMOUNT_COLLATERAL * 2); // 🛠️ Mint tokens first
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL * 2);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        uint256 balance = dsce.getCollateralBalanceOfUser(USER, weth);
        assertEq(balance, AMOUNT_COLLATERAL * 2, "Should allow multiple deposits");
        vm.stopPrank();
    }

    // Minting Tests
    function testMintDscUpdatesBalance() public depositedCollateral {
        vm.startPrank(USER);
        uint256 amountToMintt = AMOUNT_COLLATERAL / 2;
        dsce.mintDsc(amountToMintt);
        (uint256 totalDscMinted,) = dsce.getAccountInformation(USER);
        assertEq(totalDscMinted, amountToMintt, "Should update DSC balance");
        vm.stopPrank();
    }

    function testBurnDscUpdatesBalance() public depositedCollateral {
        vm.startPrank(USER);
        uint256 amountToMintt = AMOUNT_COLLATERAL / 2;
        dsce.mintDsc(amountToMintt);
        dsc.approve(address(dsce), amountToMintt);
        dsce.burnDsc(amountToMintt / 2);
        (uint256 totalDscMinted,) = dsce.getAccountInformation(USER);
        assertEq(totalDscMinted, amountToMintt / 2, "Should update DSC balance after burn");
        vm.stopPrank();
    }

    // Edge Cases
    function testHealthFactorCalculationWithZeroDsc() public view {
        uint256 healthFactor = dsce.calculateHealthFactor(0, 100 ether);
        assertEq(healthFactor, type(uint256).max, "Should return max uint256 for zero DSC");
    }

    function testHealthFactorCalculationWithZeroCollateral() public view {
        uint256 healthFactor = dsce.calculateHealthFactor(100 ether, 0);
        assertEq(healthFactor, 0, "Should return 0 for zero collateral");
    }

    function testRevertsIfMintedDscBreaksHealthFactor() public {
        (, int256 price,,,) = MockV3Aggregator(ethUsdPriceFeed).latestRoundData();
        amountToMint = (AMOUNT_COLLATERAL * (uint256(price) * dsce.getAdditionalFeedPrecision())) / dsce.getPrecision();
        vm.startPrank(USER);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);

        uint256 expectedHealthFactor =
            dsce.calculateHealthFactor(amountToMint, dsce.getUsdValue(weth, AMOUNT_COLLATERAL));
        vm.expectRevert(abi.encodeWithSelector(DSCEngine.DSCEngine__BreaksHealthFactor.selector, expectedHealthFactor));
        dsce.depositCollateralAndMintDsc(weth, AMOUNT_COLLATERAL, amountToMint);
        vm.stopPrank();
    }
}
